#!/usr/bin/env python3
"""GeoSocial V1: importa el CSV INEGI seleccionado al esquema geosocial_v1_esquema.sql.

Instalar: pip install 'psycopg[binary]>=3.1'
Ejecutar: python importar_inegi_2020.py --csv inegi_coatzacoalcos_2020_seleccion.csv
Requiere DATABASE_URL (PostgreSQL), o --dsn.
"""
import argparse
import csv
import hashlib
import json
import os
from collections import Counter
from datetime import date
from decimal import Decimal, InvalidOperation
from pathlib import Path

COLUMNS = [
 'POBTOT','POBFEM','POBMAS','P_60YMAS','P_60YMAS_F','P_60YMAS_M',
 'POB65_MAS','PSINDER','P_15YMAS','P15YM_AN','P15YM_SE','P15PRI_IN',
 'GRAPROES','PCON_DISC','VIVPARH_CV','VPH_PISOTI','VPH_S_ELEC',
 'VPH_AGUAFV','VPH_NODREN','VPH_NDEAED','P3A5_NOA','P6A11_NOA',
 'P12A14NOA','P15SEC_IN','PDER_SS','PCON_LIMI','VPH_1CUART',
 'PRO_OCUP_C','VPH_SINCINT','VPH_INTER'
]
IDENTIFIERS = ['ENTIDAD','MUN','LOC','AGEB','MZA']
DATASET = 'Principales resultados por AGEB y manzana urbana 2020 (GeoSocial: seleccion Coatzacoalcos)'
VERSION = 'INEGI-2020-seleccion-v1'


def sha256_file(path):
    h = hashlib.sha256()
    with path.open('rb') as fp:
        for chunk in iter(lambda: fp.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def parse_csv(path):
    """Valida el archivo completo antes de abrir una transacción de BD."""
    rows = []
    special = Counter()
    levels = Counter()
    seen = set()
    with path.open(encoding='utf-8-sig', newline='') as stream:
        reader = csv.DictReader(stream)
        expected = IDENTIFIERS + COLUMNS
        missing = set(expected) - set(reader.fieldnames or [])
        if missing:
            raise ValueError('Columnas ausentes: ' + ', '.join(sorted(missing)))
        for line, raw in enumerate(reader, start=2):
            if (raw['ENTIDAD'],raw['MUN'],raw['LOC']) != ('30','039','0001'):
                raise ValueError(f'Linea {line}: territorio fuera de Coatzacoalcos 300390001')
            ent,mun,loc,ageb,mza = (raw[k].strip() for k in IDENTIFIERS)
            if (len(ent),len(mun),len(loc),len(ageb),len(mza)) != (2,3,4,4,3):
                raise ValueError(f'Linea {line}: longitud incorrecta de clave geoestadistica')
            if ageb == '0000' and mza == '000':
                level='localidad'; geo=ent+mun+loc; parent=None
            elif ageb != '0000' and mza == '000':
                level='ageb'; geo=ent+mun+loc+ageb; parent=ent+mun+loc
            elif ageb != '0000' and mza != '000':
                level='manzana'; geo=ent+mun+loc+ageb+mza; parent=ent+mun+loc+ageb
            else:
                raise ValueError(f'Linea {line}: combinacion AGEB/MZA invalida')
            if (level,geo) in seen:
                raise ValueError(f'Linea {line}: unidad geografia duplicada: {level} {geo}')
            seen.add((level,geo))
            vals={}
            specials={}
            for code in COLUMNS:
                token = raw[code].strip()
                if token in ('*','N/D',''):
                    vals[code.lower()]=None
                    specials[code]=token if token else 'VACIO'
                    special[token if token else 'VACIO']+=1
                else:
                    try:
                        d=Decimal(token)
                    except InvalidOperation as exc:
                        raise ValueError(f'Linea {line}: {code} no numerico: {token!r}') from exc
                    if not d.is_finite():
                        raise ValueError(f'Linea {line}: {code} no finito')
                    vals[code.lower()]=d
            rows.append((level,geo,ageb,mza,parent,vals,specials))
            levels[level]+=1
    if not rows:
        raise ValueError('CSV vacio')
    return rows,levels,special


def one_id(cur,sql,params):
    cur.execute(sql,params)
    return cur.fetchone()[0]


def import_data(dsn,csv_path,original_path=None):
    try:
        import psycopg
        from psycopg.types.json import Jsonb
    except ImportError as exc:
        raise SystemExit("Falta psycopg. Instala con: pip install 'psycopg[binary]>=3.1'") from exc

    rows,levels,specials=parse_csv(csv_path)
    fingerprint=sha256_file(csv_path)
    # Nombre del archivo original (no implica que el checksum pertenezca a ese original).
    origin_name = original_path.name if original_path else csv_path.name
    print('Archivo validado:',csv_path)
    print('Registros:',len(rows),'Distribucion:',dict(levels),'Marcadores:',dict(specials))

    with psycopg.connect(dsn) as conn:
        with conn.cursor() as diagnostic_cur:
            diagnostic_cur.execute("SELECT current_database(), current_schema(), current_user, inet_server_addr()::text, inet_server_port()")
            print('CONEXION (BD, esquema, usuario, host, puerto):', diagnostic_cur.fetchone(), flush=True)
        conn.commit()
        with conn.transaction():
            with conn.cursor() as cur:
                entity_id=one_id(cur,"""
                    INSERT INTO entidad_federativa (cve_ent,nombre)
                    VALUES ('30','Veracruz de Ignacio de la Llave')
                    ON CONFLICT(cve_ent) DO UPDATE SET nombre=EXCLUDED.nombre
                    RETURNING id
                """,())
                mun_id=one_id(cur,"""
                    INSERT INTO municipio (entidad_id,cve_mun,nombre)
                    VALUES (%s,'039','Coatzacoalcos')
                    ON CONFLICT(entidad_id,cve_mun) DO UPDATE SET nombre=EXCLUDED.nombre
                    RETURNING id
                """,(entity_id,))
                loc_id=one_id(cur,"""
                    INSERT INTO localidad (municipio_id,cve_loc,nombre)
                    VALUES (%s,'0001','Coatzacoalcos')
                    ON CONFLICT(municipio_id,cve_loc) DO UPDATE SET nombre=EXCLUDED.nombre
                    RETURNING id
                """,(mun_id,))
                cur.execute("SELECT id FROM fuente WHERE siglas='INEGI'")
                source_row = cur.fetchone()
                if source_row is None:
                    raise ValueError('Falta fuente INEGI; revisa el esquema SQL V1')
                source_id = source_row[0]
                dataset_id=one_id(cur,"""
                    INSERT INTO conjunto_datos
                    (fuente_id,nombre,anio_referencia,fecha_descarga,nombre_archivo,sha256_archivo,version)
                    VALUES (%s,%s,2020,%s,%s,%s,%s)
                    ON CONFLICT(fuente_id,nombre,anio_referencia,version)
                    DO UPDATE SET fecha_descarga=EXCLUDED.fecha_descarga,
                                  nombre_archivo=EXCLUDED.nombre_archivo,
                                  sha256_archivo=EXCLUDED.sha256_archivo
                    RETURNING id
                """,(source_id,DATASET,date.today(),origin_name,fingerprint,VERSION))

                ids={}
                for level in ('localidad','ageb','manzana'):
                    for lev,geo,ageb,mza,parent,vals,special in rows:
                        if lev != level: continue
                        parent_id=ids.get(parent) if parent else None
                        if parent is not None and parent_id is None:
                            raise ValueError(f'Falta unidad padre de {geo}: {parent}')
                        unit_id=one_id(cur,"""
                            INSERT INTO unidad_geografica
                                (localidad_id,unidad_padre_id,tipo,cvegeo,cve_ageb,cve_mza,anio_marco)
                            VALUES (%s,%s,%s,%s,%s,%s,2020)
                            ON CONFLICT(tipo,cvegeo,anio_marco)
                            DO UPDATE SET unidad_padre_id=EXCLUDED.unidad_padre_id
                            RETURNING id
                        """,(loc_id,parent_id,level,geo,
                              ageb if level != 'localidad' else None,
                              mza if level == 'manzana' else None))
                        ids[geo]=unit_id

                numeric_columns=[code.lower() for code in COLUMNS]
                col_sql=','.join(numeric_columns)
                val_sql=','.join(['%s']*(2+len(COLUMNS)+1))
                updates=','.join(f'{col}=EXCLUDED.{col}' for col in numeric_columns)
                statement=f'''INSERT INTO datos_censales
                    (unidad_geografica_id,conjunto_datos_id,{col_sql},estados_especiales)
                    VALUES ({val_sql})
                    ON CONFLICT(unidad_geografica_id,conjunto_datos_id)
                    DO UPDATE SET {updates},estados_especiales=EXCLUDED.estados_especiales'''
                for level,geo,ageb,mza,parent,vals,special in rows:
                    parameters=[ids[geo],dataset_id]+[vals[code] for code in numeric_columns]+[Jsonb(special)]
                    cur.execute(statement,parameters)
                cur.execute('''INSERT INTO importacion
                    (conjunto_datos_id,fin,estado,filas_leidas,filas_importadas,detalle)
                    VALUES (%s,now(),'completada',%s,%s,%s)''',
                    (dataset_id,len(rows),len(rows),'Importacion reproducible de CSV seleccionado; hash SHA-256 del archivo seleccionado: '+fingerprint))
        # Confirma la transacción de forma explícita antes de comprobar la persistencia.
        conn.commit()
        with conn.cursor() as verify_cur:
            verify_cur.execute("SELECT COUNT(*) FROM datos_censales WHERE conjunto_datos_id=%s", (dataset_id,))
            count = verify_cur.fetchone()[0]
            print(f'VERIFICACION EN LA CONEXION: {count} filas de datos_censales para conjunto_id={dataset_id}', flush=True)
            if count != len(rows):
                raise RuntimeError(f'La base contiene {count} filas, pero el CSV tiene {len(rows)}')
        conn.commit()
    # Segunda conexion independiente confirma que los datos son visibles tras commit.
    with psycopg.connect(dsn) as check_conn:
        with check_conn.cursor() as check_cur:
            check_cur.execute("SELECT COUNT(*) FROM datos_censales WHERE conjunto_datos_id=%s", (dataset_id,))
            persisted = check_cur.fetchone()[0]
            check_cur.execute('SELECT current_database(), current_schema()')
            db_identity = check_cur.fetchone()
    if persisted != len(rows):
        raise RuntimeError(f'Error de persistencia: {persisted} filas visibles en otra conexion, esperadas {len(rows)}')
    print(f'IMPORTACION OK Y CONFIRMADA: {persisted} filas en base={db_identity[0]}, esquema={db_identity[1]}, conjunto_datos_id={dataset_id}')
    print('Geometrias todavia NULL; importar cartografia 2020 en un paso separado.')


def main():
    parser=argparse.ArgumentParser(description='Carga INEGI 2020 a GeoSocial PostgreSQL/PostGIS V1')
    parser.add_argument('--csv',type=Path,default=Path(__file__).parent/'inegi_coatzacoalcos_2020_seleccion.csv')
    parser.add_argument('--dsn',default=os.environ.get('DATABASE_URL'),help='DSN PostgreSQL; preferible definir DATABASE_URL')
    parser.add_argument('--source-file',type=Path,help='Nombre/ruta de CSV original para metadatos; no se importa completo')
    args=parser.parse_args()
    if not args.dsn: parser.error('Define DATABASE_URL o proporciona --dsn')
    if not args.csv.is_file(): parser.error('No existe CSV: '+str(args.csv))
    if args.source_file and not args.source_file.is_file(): parser.error('No existe archivo original: '+str(args.source_file))
    import_data(args.dsn,args.csv,args.source_file)

if __name__=='__main__':
    main()
