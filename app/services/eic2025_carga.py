import csv
import logging
import tempfile
from pathlib import Path
from app.core.database import connect
from scripts.resumen_eic2025 import calcular
from app.services.eic2025_indicadores import INDICADORES_EIC2025

logger = logging.getLogger(__name__)
MAX_BYTES_POR_CSV = 2 * 1024 * 1024 * 1024
TAM_BLOQUE = 1024 * 1024

SQL_UPSERT = """
INSERT INTO public.indicadores_encuesta
(fuente, anio, cvegeo, clave_indicador, nombre_indicador, grupo,
 archivo_origen, variable_origen, numerador_expandido, denominador_expandido,
 registros_validos, porcentaje, estado, nota, indicador_id, conjunto_datos_id)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 'preliminar', %s, %s, %s)
ON CONFLICT (fuente, anio, cvegeo, clave_indicador)
DO UPDATE SET nombre_indicador = EXCLUDED.nombre_indicador,
 grupo = EXCLUDED.grupo, archivo_origen = EXCLUDED.archivo_origen,
 variable_origen = EXCLUDED.variable_origen,
 numerador_expandido = EXCLUDED.numerador_expandido,
 denominador_expandido = EXCLUDED.denominador_expandido,
 registros_validos = EXCLUDED.registros_validos,
 porcentaje = EXCLUDED.porcentaje, nota = EXCLUDED.nota,
 estado = 'preliminar', indicador_id = EXCLUDED.indicador_id,
 conjunto_datos_id = EXCLUDED.conjunto_datos_id, error_estandar = NULL,
 coeficiente_variacion = NULL, intervalo_inferior = NULL,
 intervalo_superior = NULL, fecha_importacion = CURRENT_TIMESTAMP
"""

def _copiar_csv(archivo, destino: Path):
    if not (archivo.filename or '').lower().endswith('.csv'):
        raise ValueError('Los dos archivos deben estar en formato CSV.')
    bytes_total = 0
    with destino.open('wb') as salida:
        while True:
            bloque = archivo.file.read(TAM_BLOQUE)
            if not bloque:
                break
            bytes_total += len(bloque)
            if bytes_total > MAX_BYTES_POR_CSV:
                raise ValueError('Un CSV supera el límite de 2 GiB.')
            salida.write(bloque)
    if bytes_total == 0:
        raise ValueError('Se recibió un CSV vacío.')

def _registrar_catalogo_eic(cur):
    """Registra el conjunto, definiciones y disponibilidad municipal EIC."""
    cur.execute("""
        INSERT INTO public.fuente (siglas, nombre, url_oficial)
        VALUES ('INEGI', 'Instituto Nacional de Estadística y Geografía',
                'https://www.inegi.org.mx/')
        ON CONFLICT (siglas) DO UPDATE SET nombre = EXCLUDED.nombre
        RETURNING id
    """)
    fuente_id = cur.fetchone()['id']

    nombre_conjunto = 'Encuesta Intercensal 2025 - Coatzacoalcos'

    cur.execute("""
        SELECT id
        FROM public.conjunto_datos
        WHERE fuente_id = %s
          AND nombre = %s
          AND anio_referencia = 2025
        ORDER BY id DESC
        LIMIT 1
    """, (fuente_id, nombre_conjunto))

    conjunto_existente = cur.fetchone()

    if conjunto_existente:
        conjunto_id = conjunto_existente['id']

        cur.execute("""
            UPDATE public.conjunto_datos
            SET fecha_descarga = CURRENT_DATE,
                url_origen = 'https://www.inegi.org.mx/',
                nombre_archivo = 'Viviendas30.csv + Personas30.csv'
            WHERE id = %s
        """, (conjunto_id,))
    else:
        cur.execute("""
            INSERT INTO public.conjunto_datos
                (fuente_id, nombre, anio_referencia, fecha_publicacion,
                 fecha_descarga, url_origen, nombre_archivo, version)
            VALUES (%s, %s, 2025, NULL, CURRENT_DATE,
                    'https://www.inegi.org.mx/',
                    'Viviendas30.csv + Personas30.csv', 'preliminar')
            RETURNING id
        """, (fuente_id, nombre_conjunto))

        conjunto_id = cur.fetchone()['id']

    ids = {}
    definiciones = {i.clave: i for i in INDICADORES_EIC2025}
    for clave, definicion in definiciones.items():
        cur.execute("""
            INSERT INTO public.indicador_definicion
                (fuente_tipo, clave, nombre, grupo, descripcion, unidad,
                 metodo_calculo, columna_origen, activo)
            VALUES ('eic', %s, %s, %s, %s, 'porcentaje', %s, %s, TRUE)
            ON CONFLICT (fuente_tipo, clave)
            DO UPDATE SET nombre = EXCLUDED.nombre,
                grupo = EXCLUDED.grupo, descripcion = EXCLUDED.descripcion,
                unidad = EXCLUDED.unidad,
                metodo_calculo = EXCLUDED.metodo_calculo,
                columna_origen = EXCLUDED.columna_origen, activo = TRUE
            RETURNING id
        """, (clave, definicion.etiqueta, definicion.grupo,
              definicion.nota or 'Estimación exploratoria municipal EIC 2025.',
              'Porcentaje de respuestas válidas con la condición indicada.',
              definicion.variable))
        indicador_id = cur.fetchone()['id']
        ids[clave] = indicador_id
        cur.execute("""
            INSERT INTO public.indicador_disponibilidad
                (indicador_id, conjunto_datos_id, nivel_geografico,
                 representacion, estado, notas)
            VALUES (%s, %s, 'municipio', 'resumen', 'preliminar',
                    'Cobertura municipal Coatzacoalcos (30039); estimación exploratoria.')
            ON CONFLICT (indicador_id, conjunto_datos_id, nivel_geografico)
            DO UPDATE SET representacion = EXCLUDED.representacion,
                estado = EXCLUDED.estado, notas = EXCLUDED.notas
        """, (indicador_id, conjunto_id))
    return conjunto_id, ids


def importar_csv_eic2025(viviendas, personas):
    with tempfile.TemporaryDirectory(prefix='geosocial_eic2025_') as temporal:
        carpeta = Path(temporal)
        rutas = {'viviendas': carpeta / 'viviendas.csv',
                 'personas': carpeta / 'personas.csv'}
        _copiar_csv(viviendas, rutas['viviendas'])
        _copiar_csv(personas, rutas['personas'])
        resultado = calcular(rutas)  # Motor ya probado por CLI

    if resultado.get('territorio') != '30039' or resultado.get('periodo') != 2025:
        raise ValueError('El procesamiento devolvió una cobertura territorial o periodo inesperado.')
    indicadores = resultado.get('indicadores', [])
    if len(indicadores) != 12 or len({i['clave'] for i in indicadores}) != 12:
        raise ValueError('El conjunto procesado no contiene los 12 indicadores esperados.')
    for tipo in ('viviendas', 'personas'):
        control = resultado['archivos'].get(tipo, {})
        if control.get('registros_municipio', 0) == 0:
            raise ValueError(f'El archivo {tipo} no contiene registros de Coatzacoalcos.')
        if control.get('factor_invalido', 0):
            raise ValueError(f'{tipo}: se encontraron factores de expansión inválidos.')
        if control.get('muestra_insuficiente', 0):
            raise ValueError(f'{tipo}: COBERTURA=3. No se importarán estos tabulados.')
        if control.get('cobertura_1', 0):
            raise ValueError(f'{tipo}: cobertura censal inesperada para el municipio.')
    for i in indicadores:
        if (i['porcentaje_exploratorio'] is None
                or not i['denominador_expandido']
                or i['registros_validos'] <= 0):
            raise ValueError(f"Indicador sin datos suficientes: {i['clave']}")

    with connect() as conexion:
        with conexion.cursor() as cur:
            conjunto_id, ids_indicadores = _registrar_catalogo_eic(cur)
            for i in indicadores:
                cur.execute(SQL_UPSERT, (
                    'EIC 2025', 2025, '30039', i['clave'], i['nombre'],
                    i['grupo'], i['archivo'], i['variable'],
                    i['numerador_expandido'], i['denominador_expandido'],
                    i['registros_validos'], i['porcentaje_exploratorio'],
                    i.get('nota', ''), ids_indicadores[i['clave']], conjunto_id,
                ))
    logger.info('Se actualizaron 12 indicadores EIC2025 preliminares para 30039')
    return {
        'fuente': 'EIC 2025', 'cvegeo': '30039', 'anio': 2025,
        'estado': 'preliminar', 'indicadores_actualizados': len(indicadores),
        'conjunto_datos_id': conjunto_id,
        'archivos': resultado['archivos'],
        'aviso': 'Tabulados exploratorios sin medidas de precisión muestral; no publicables.',
    }