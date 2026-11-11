"""Procesa el CSV original del Censo INEGI 2020, sin modificarlo."""
import csv
import hashlib
import os
import shutil
import tempfile
from pathlib import Path

from app.core.database import connect
from scripts.importar_inegi_2020 import (  # Importador actualizado de 7 localidades
    COLUMNS, IDENTIFIERS, LOCALIDADES_URBANAS, import_data, parse_csv,
)

ROOT = Path(__file__).resolve().parents[2]
ORIGINALES = ROOT / 'data' / 'originales'
MAX_BYTES = 150 * 1024 * 1024


def preparar_censo_2020(original: Path, salida: Path) -> dict:
    """Filtra el archivo original de Veracruz hacia las 7 localidades urbanas."""
    incluidos = 0
    with original.open('r', encoding='utf-8-sig', newline='') as origen, \
         salida.open('w', encoding='utf-8', newline='') as destino:
        reader = csv.DictReader(origen)
        faltantes = set(IDENTIFIERS + COLUMNS) - set(reader.fieldnames or [])
        if faltantes:
            raise ValueError('El archivo no corresponde al formato esperado de INEGI 2020. '
                             f'Columnas ausentes: {", ".join(sorted(faltantes))}')
        writer = csv.DictWriter(destino, fieldnames=IDENTIFIERS + COLUMNS)
        writer.writeheader()
        for row in reader:
            if (row['ENTIDAD'].strip(), row['MUN'].strip()) != ('30', '039'):
                continue
            if row['LOC'].strip() not in LOCALIDADES_URBANAS:
                continue
            if row['AGEB'].strip() == '0000' and row['MZA'].strip() != '000':
                raise ValueError('Se encontró un registro territorial inconsistente')
            writer.writerow({field: row[field] for field in IDENTIFIERS + COLUMNS})
            incluidos += 1
    if not incluidos:
        raise ValueError('No se encontraron registros urbanos del municipio de Coatzacoalcos')
    # Comprobación completa de longitudes, jerarquía, duplicados y valores numéricos.
    _, niveles, especiales = parse_csv(salida)
    return {'filas_seleccionadas': incluidos, 'niveles': dict(niveles),
            'marcadores_especiales': dict(especiales)}


def importar_archivo_original(archivo, nombre_original: str, dsn: str) -> dict:
    """Recibe un UploadFile de FastAPI, conserva el original y actualiza Postgres."""
    if not nombre_original.lower().endswith('.csv'):
        raise ValueError('Selecciona un archivo CSV original de INEGI')
    ORIGINALES.mkdir(parents=True, exist_ok=True)
    # Archivo temporal privado: nunca se publica bajo /static.
    with tempfile.TemporaryDirectory(prefix='gs_inegi_') as tmp:
        original = Path(tmp) / 'original.csv'
        seleccionado = Path(tmp) / 'seleccionado.csv'
        digest = hashlib.sha256()
        tamano = 0
        with original.open('wb') as dst:
            while chunk := archivo.file.read(1024 * 1024):
                tamano += len(chunk)
                if tamano > MAX_BYTES:
                    raise ValueError('El CSV supera el máximo permitido de 150 MiB')
                digest.update(chunk)
                dst.write(chunk)
        if tamano == 0:
            raise ValueError('Archivo vacío')
        resumen = preparar_censo_2020(original, seleccionado)
        # No se borra el conjunto antiguo: se actualiza mediante ON CONFLICT.
        carga = import_data(dsn, seleccionado, original_path=original,
                            original_filename=Path(nombre_original.replace('\\','/')).name)
        archivo_respaldo = ORIGINALES / (digest.hexdigest() + '.csv')
        if not archivo_respaldo.exists():
            shutil.copy2(original, archivo_respaldo)
        return {**resumen, **carga,
                'sha256_original': digest.hexdigest(),
                'respaldo': str(archivo_respaldo.relative_to(ROOT))}


def listar_conjuntos_censales() -> list[dict]:
    with connect() as conn, conn.cursor() as cur:
        cur.execute('''
            SELECT cd.id, cd.nombre, cd.nombre_archivo, cd.anio_referencia,
                   cd.version, cd.fecha_descarga, COUNT(dc.id) AS registros
            FROM conjunto_datos cd
            JOIN fuente f ON f.id = cd.fuente_id
            LEFT JOIN datos_censales dc ON dc.conjunto_datos_id = cd.id
            WHERE f.siglas = 'INEGI'
              AND cd.nombre LIKE 'Principales resultados por AGEB y manzana urbana%'
            GROUP BY cd.id
            ORDER BY cd.anio_referencia DESC, cd.id DESC
        ''')
        return cur.fetchall()


def eliminar_conjunto_censal(conjunto_id: int) -> dict | None:
    """Elimina UN conjunto censal y sus registros; conserva geometrías y archivos originales."""
    with connect() as conn, conn.cursor() as cur:
        cur.execute('''
            SELECT cd.id, cd.nombre FROM conjunto_datos cd
            JOIN fuente f ON f.id = cd.fuente_id
            WHERE cd.id = %s AND f.siglas = 'INEGI'
              AND cd.nombre LIKE 'Principales resultados por AGEB y manzana urbana%'
            FOR UPDATE OF cd
        ''', (conjunto_id,))
        conjunto = cur.fetchone()
        if conjunto is None:
            return None
        cur.execute('DELETE FROM importacion WHERE conjunto_datos_id = %s', (conjunto_id,))
        cur.execute('DELETE FROM datos_censales WHERE conjunto_datos_id = %s', (conjunto_id,))
        eliminados = cur.rowcount
        cur.execute('DELETE FROM conjunto_datos WHERE id = %s', (conjunto_id,))
        return {'id': conjunto_id, 'nombre': conjunto['nombre'],
                'registros_eliminados': eliminados,
                'geometrias_conservadas': True,
                'archivo_original_conservado': True}
