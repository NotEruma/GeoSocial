import csv
import logging
import tempfile
from pathlib import Path

from app.core.database import connect
from scripts.resumen_eic2025 import calcular

logger = logging.getLogger(__name__)
MAX_BYTES_POR_CSV = 2 * 1024 * 1024 * 1024
TAM_BLOQUE = 1024 * 1024

SQL_UPSERT = """
INSERT INTO public.indicadores_encuesta
(fuente, anio, cvegeo, clave_indicador, nombre_indicador, grupo,
 archivo_origen, variable_origen, numerador_expandido, denominador_expandido,
 registros_validos, porcentaje, estado, nota)
VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 'preliminar', %s)
ON CONFLICT (fuente, anio, cvegeo, clave_indicador)
DO UPDATE SET nombre_indicador = EXCLUDED.nombre_indicador,
 grupo = EXCLUDED.grupo, archivo_origen = EXCLUDED.archivo_origen,
 variable_origen = EXCLUDED.variable_origen,
 numerador_expandido = EXCLUDED.numerador_expandido,
 denominador_expandido = EXCLUDED.denominador_expandido,
 registros_validos = EXCLUDED.registros_validos,
 porcentaje = EXCLUDED.porcentaje, nota = EXCLUDED.nota,
 estado = 'preliminar', error_estandar = NULL,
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
                raise ValueError('Un CSV supera el límite de 400 MiB.')
            salida.write(bloque)
    if bytes_total == 0:
        raise ValueError('Se recibió un CSV vacío.')


def importar_csv_eic2025(viviendas, personas):
    """Valida ambos CSV, calcula fuera de la BD y actualiza 12 indicadores atómicamente."""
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

    # Transacción única; rollback automático si ocurre un error.
    with connect() as conexion:
        with conexion.cursor() as cur:
            for i in indicadores:
                cur.execute(SQL_UPSERT, (
                    'EIC 2025', 2025, '30039', i['clave'], i['nombre'],
                    i['grupo'], i['archivo'], i['variable'],
                    i['numerador_expandido'], i['denominador_expandido'],
                    i['registros_validos'], i['porcentaje_exploratorio'],
                    i.get('nota', ''),
                ))
    logger.info('Se actualizaron 12 indicadores EIC2025 preliminares para 30039')
    return {
        'fuente': 'EIC 2025', 'cvegeo': '30039', 'anio': 2025,
        'estado': 'preliminar', 'indicadores_actualizados': len(indicadores),
        'archivos': resultado['archivos'],
        'aviso': 'Tabulados exploratorios sin medidas de precisión muestral; no publicables.',
    }
