from pathlib import Path
import os
import sys

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Header, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel
import psycopg
from psycopg.rows import dict_row

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / '.env')
sys.path.insert(0, str(ROOT / 'scripts'))
from importar_inegi_2020 import import_data  # noqa: E402

app = FastAPI(title='GeoSocial', version='0.1.0')

INDICADORES = {
    'pobtot': 'Poblacion total',
    'p_60ymas': 'Personas de 60 anos o mas',
    'psinder': 'Sin afiliacion a servicios de salud',
    'p15ym_an': 'Personas analfabetas de 15 anos o mas',
    'pcon_disc': 'Poblacion con discapacidad',
    'vph_aguafv': 'Viviendas sin agua entubada',
    'vph_nodren': 'Viviendas sin drenaje',
    'vph_s_elec': 'Viviendas sin electricidad',
    'vph_pisoti': 'Viviendas con piso de tierra',
    'vph_sincint': 'Viviendas sin computadora ni internet',
}


def connect():
    dsn = os.getenv('DATABASE_URL')
    if not dsn:
        raise HTTPException(503, 'Falta DATABASE_URL en .env')
    try:
        return psycopg.connect(dsn, row_factory=dict_row, connect_timeout=5)
    except psycopg.OperationalError:
        raise HTTPException(503, 'No se pudo conectar a PostgreSQL. Revisa host, usuario y contrasena.') from None


@app.get('/')
def index():
    return FileResponse(ROOT / 'app/static/index.html')


@app.get('/api/salud')
def salud():
    with connect() as conn:
        try:
            with conn.cursor() as cur:
                cur.execute('SELECT current_database() AS base, current_schema() AS esquema, current_user AS usuario')
                identidad = cur.fetchone()
                cur.execute('SELECT COUNT(*) AS n FROM datos_censales')
                cantidad = cur.fetchone()['n']
                cur.execute('SELECT COUNT(*) AS n FROM unidad_geografica WHERE geom IS NOT NULL')
                geometria = cur.fetchone()['n']
        except psycopg.errors.UndefinedTable:
            raise HTTPException(503, 'Faltan tablas: ejecuta el SQL V1 en esta base de datos.') from None
    return {**identidad, 'registros_censales': cantidad, 'geometrias_cargadas': geometria}


@app.get('/api/indicadores')
def indicadores():
    return [{'codigo': code, 'nombre': name} for code, name in INDICADORES.items()]


@app.get('/api/resumen')
def resumen():
    with connect() as conn, conn.cursor() as cur:
        cur.execute('''SELECT ug.tipo, COUNT(*) AS cantidad
                       FROM datos_censales dc JOIN unidad_geografica ug ON ug.id = dc.unidad_geografica_id
                       GROUP BY ug.tipo ORDER BY ug.tipo''')
        niveles = cur.fetchall()
        cur.execute('''SELECT f.siglas AS fuente, cd.nombre, cd.anio_referencia, count(dc.id) AS registros
                       FROM conjunto_datos cd JOIN fuente f ON f.id = cd.fuente_id
                       LEFT JOIN datos_censales dc ON dc.conjunto_datos_id = cd.id
                       GROUP BY cd.id, f.siglas ORDER BY cd.id''')
        datasets = cur.fetchall()
    return {'niveles': niveles, 'conjuntos': datasets}


@app.get('/api/territorios')
def territorios(
    nivel: str = Query('ageb', pattern='^(localidad|ageb|manzana)$'),
    indicador: str = 'pobtot',
    anio: int = 2020,
    limit: int = Query(100, ge=1, le=500),
    offset: int = Query(0, ge=0),
):
    if indicador not in INDICADORES:
        raise HTTPException(400, 'Indicador no permitido')
    # El identificador SQL se obtiene EXCLUSIVAMENTE de lista blanca.
    columna = indicador
    with connect() as conn, conn.cursor() as cur:
        cur.execute(f'''SELECT ug.cvegeo, ug.tipo, dc.{columna} AS valor,
                       dc.estados_especiales ->> %s AS marca,
                       (ug.geom IS NOT NULL) AS tiene_geometria,
                       cd.anio_referencia
                       FROM datos_censales dc
                       JOIN unidad_geografica ug ON ug.id = dc.unidad_geografica_id
                       JOIN conjunto_datos cd ON cd.id = dc.conjunto_datos_id
                       WHERE ug.tipo = %s AND cd.anio_referencia = %s
                         AND ug.cvegeo LIKE '300390001%%'
                       ORDER BY ug.cvegeo LIMIT %s OFFSET %s''',
                    (columna.upper(), nivel, anio, limit, offset))
        return {'datos': cur.fetchall(), 'nivel': nivel, 'indicador': indicador, 'anio': anio}


@app.get('/api/mapa')
def mapa(indicador: str = 'pobtot', nivel: str = Query('ageb', pattern='^(ageb|manzana)$'), anio: int = 2020, limit: int = Query(1000, ge=1, le=5000)):
    if indicador not in INDICADORES:
        raise HTTPException(400, 'Indicador no permitido')
    with connect() as conn, conn.cursor() as cur:
        cur.execute(f'''SELECT ug.cvegeo, dc.{indicador} AS valor, ST_AsGeoJSON(ug.geom)::jsonb AS geometry
                        FROM datos_censales dc
                        JOIN unidad_geografica ug ON ug.id=dc.unidad_geografica_id
                        JOIN conjunto_datos cd ON cd.id=dc.conjunto_datos_id
                        WHERE ug.tipo=%s AND cd.anio_referencia=%s
                          AND ug.cvegeo LIKE '300390001%%' AND ug.geom IS NOT NULL
                        ORDER BY ug.cvegeo LIMIT %s''', (nivel, anio, limit))
        rows = cur.fetchall()
    return {'type': 'FeatureCollection', 'features': [
        {'type': 'Feature', 'geometry': row['geometry'], 'properties': {'cvegeo': row['cvegeo'], 'valor': float(row['valor']) if row['valor'] is not None else None}}
        for row in rows
    ]}


class ImportRequest(BaseModel):
    confirmar: bool = False


@app.post('/api/admin/importar-inegi')
def importar(payload: ImportRequest, x_admin_token: str | None = Header(default=None)):
    expected_token = os.getenv('ADMIN_IMPORT_TOKEN')
    if not expected_token or len(expected_token) < 16 or x_admin_token != expected_token:
        raise HTTPException(403, 'Token administrativo no configurado o incorrecto')
    if not payload.confirmar:
        raise HTTPException(400, 'Debes confirmar explicitamente la importacion')
    csv_path = ROOT / 'data/inegi_coatzacoalcos_2020_seleccion.csv'
    if not csv_path.is_file():
        raise HTTPException(404, 'No existe el CSV seleccionado en data/')
    dsn = os.getenv('DATABASE_URL')
    if not dsn:
        raise HTTPException(503, 'Falta DATABASE_URL')
    try:
        import_data(dsn, csv_path)
    except Exception as exc:
        # No revelamos la contraseña/DSN ni detalles internos en respuesta web.
        print(f'ERROR DE IMPORTACION: {type(exc).__name__}: {exc}', flush=True)
        raise HTTPException(500, 'La importacion fallo; revisa la terminal del servidor.') from None
    return {'mensaje': 'Importacion confirmada. Consulta /api/salud y /api/resumen.'}