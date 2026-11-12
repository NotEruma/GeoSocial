"""Registra metadatos reales de los conjuntos importados; reejecutable.

Invocar desde la raíz: python -m scripts.sincronizar_catalogo
"""
from dotenv import load_dotenv
load_dotenv()
from app.core.database import connect
from app.core.indicadores import INDICADORES

NOMBRES_CENSO = {
    'pobtot':'Población total', 'pobfem':'Población femenina',
    'pobmas':'Población masculina', 'p_60ymas':'Personas de 60 años y más',
    'p_60ymas_f':'Mujeres de 60 años y más', 'p_60ymas_m':'Hombres de 60 años y más',
    'pob65_mas':'Personas de 65 años y más',
    'psinder':'Población sin afiliación a servicios de salud',
    'p_15ymas':'Población de 15 años y más',
    'p15ym_an':'Población de 15 años y más analfabeta',
    'p15ym_se':'Población de 15 años y más sin escolaridad',
    'p15pri_in':'Población de 15 años y más con primaria incompleta',
    'graproes':'Grado promedio de escolaridad',
    'pcon_disc':'Población con discapacidad',
    'vivparh_cv':'Viviendas particulares habitadas',
    'vph_pisoti':'Viviendas particulares habitadas con piso de tierra',
    'vph_s_elec':'Viviendas particulares habitadas sin electricidad',
    'vph_aguafv':'Viviendas particulares habitadas sin agua entubada en vivienda',
    'vph_nodren':'Viviendas particulares habitadas sin drenaje',
    'vph_ndeaed':'Viviendas particulares habitadas sin energía eléctrica, agua entubada ni drenaje',
    'p3a5_noa':'Población de 3 a 5 años que no asiste a la escuela',
    'p6a11_noa':'Población de 6 a 11 años que no asiste a la escuela',
    'p12a14noa':'Población de 12 a 14 años que no asiste a la escuela',
    'p15sec_in':'Población de 15 años y más con secundaria incompleta',
    'pder_ss':'Población derechohabiente de servicios de salud',
    'pcon_limi':'Población con limitación',
    'vph_1cuart':'Viviendas particulares habitadas con un cuarto',
    'pro_ocup_c':'Promedio de ocupantes por cuarto',
    'vph_sincint':'Viviendas particulares habitadas sin computadora ni internet',
    'vph_inter':'Viviendas particulares habitadas con internet',
}

EDUCACION = {'p15ym_an','p15ym_se','p15pri_in','graproes','p3a5_noa',
             'p6a11_noa','p12a14noa','p15sec_in'}
SALUD = {'psinder','pder_ss','pcon_disc','pcon_limi'}
PROMEDIOS = {'graproes','pro_ocup_c'}

def grupo_censo(c):
    if c in EDUCACION: return 'Educación'
    if c in SALUD: return 'Salud y discapacidad'
    if c.startswith(('vph_', 'viv')) or c == 'pro_ocup_c': return 'Vivienda'
    return 'Población'

UPSERT_INDICADOR = """
INSERT INTO public.indicador_definicion
(fuente_tipo,clave,nombre,grupo,unidad,columna_origen)
VALUES (%s,%s,%s,%s,%s,%s)
ON CONFLICT (fuente_tipo,clave)
DO UPDATE SET nombre=EXCLUDED.nombre, grupo=EXCLUDED.grupo,
              unidad=EXCLUDED.unidad,
              columna_origen=EXCLUDED.columna_origen
RETURNING id
"""
UPSERT_DISPONIBILIDAD = """
INSERT INTO public.indicador_disponibilidad
(indicador_id, conjunto_datos_id, nivel_geografico, representacion, estado)
VALUES (%s,%s,%s,%s,%s)
ON CONFLICT (indicador_id, conjunto_datos_id, nivel_geografico)
DO UPDATE SET representacion=EXCLUDED.representacion,
              estado=EXCLUDED.estado
"""

def sincronizar():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""SELECT column_name FROM information_schema.columns
                WHERE table_schema='topology' AND table_name='datos_censales'""")
            columnas = {r['column_name'] for r in cur.fetchall()}
            claves = [c for c in INDICADORES if c in columnas]
            if not claves:
                raise RuntimeError('No hay coincidencias entre INDICADORES y datos_censales')
            cur.execute("""SELECT DISTINCT cd.id, cd.anio_referencia
                FROM public.conjunto_datos cd JOIN public.datos_censales dc
                  ON dc.conjunto_datos_id=cd.id""")
            conjuntos_censo = cur.fetchall()
            censales = 0
            for c in claves:
                nombre = NOMBRES_CENSO.get(c, c.replace('_',' ').capitalize())
                unidad = 'promedio' if c in PROMEDIOS else ('viviendas' if c.startswith(('vph_','viv')) else 'personas')
                cur.execute(UPSERT_INDICADOR, ('censo',c,nombre,grupo_censo(c),unidad,c))
                indicador_id = cur.fetchone()['id']
                for cd in conjuntos_censo:
                    # Solo niveles que verdaderamente están importados con geometría.
                    cur.execute("""SELECT DISTINCT ug.tipo AS nivel
                        FROM public.datos_censales dc
                        JOIN public.unidad_geografica ug ON ug.id=dc.unidad_geografica_id
                        WHERE dc.conjunto_datos_id=%s
                          AND ug.tipo IN ('ageb','manzana') AND ug.geom IS NOT NULL""", (cd['id'],))
                    for nivel in (r['nivel'] for r in cur.fetchall()):
                        cur.execute(UPSERT_DISPONIBILIDAD,
                                    (indicador_id,cd['id'],nivel,'poligonos','importado'))
                        censales += 1
            # Registro documental propio de EIC 2025, sin cambiar el nombre del archivo original.
            cur.execute("SELECT id FROM public.fuente WHERE siglas='INEGI' LIMIT 1")
            fuente = cur.fetchone()
            if not fuente:
                raise RuntimeError('No existe fuente INEGI; revisar tabla fuente')
            nombre_eic = 'Encuesta Intercensal 2025 — resultados municipales agregados'
            version_eic = 'geosocial-eic2025-v1'
            cur.execute("""SELECT id FROM public.conjunto_datos
                WHERE fuente_id=%s AND nombre=%s AND anio_referencia=2025
                  AND version=%s LIMIT 1""", (fuente['id'],nombre_eic,version_eic))
            conjunto = cur.fetchone()
            if not conjunto:
                cur.execute("""INSERT INTO public.conjunto_datos
                    (fuente_id,nombre,anio_referencia,version)
                    VALUES (%s,%s,2025,%s) RETURNING id""",
                    (fuente['id'],nombre_eic,version_eic))
                conjunto = cur.fetchone()
            cur.execute("""SELECT DISTINCT clave_indicador, nombre_indicador,
                      grupo, archivo_origen, estado
                FROM public.indicadores_encuesta
                WHERE fuente='EIC 2025' AND anio=2025 AND cvegeo='30039'""")
            filas = cur.fetchall()
            for fila in filas:
                c = fila['clave_indicador']
                cur.execute(UPSERT_INDICADOR,
                            ('eic',c,fila['nombre_indicador'],fila['grupo'],
                             'porcentaje',fila['archivo_origen']))
                iid = cur.fetchone()['id']
                cur.execute(UPSERT_DISPONIBILIDAD,
                            (iid,conjunto['id'],'municipio','resumen',fila['estado']))
                cur.execute("""UPDATE public.indicadores_encuesta
                    SET indicador_id=%s, conjunto_datos_id=%s
                    WHERE fuente='EIC 2025' AND anio=2025 AND cvegeo='30039'
                      AND clave_indicador=%s""", (iid,conjunto['id'],c))
            # Territorio lógico para vincular posteriormente resultados normalizados.
            cur.execute("""SELECT m.id FROM public.municipio m
                JOIN public.entidad_federativa e ON e.id=m.entidad_id
                WHERE e.cve_ent='30' AND m.cve_mun='039' LIMIT 1""")
            m = cur.fetchone()
            cur.execute("""INSERT INTO public.territorio_estadistico
                (nivel_geografico,cvegeo,nombre,municipio_id)
                VALUES ('municipio','30039','Coatzacoalcos',%s)
                ON CONFLICT (nivel_geografico,cvegeo)
                DO UPDATE SET municipio_id=COALESCE(
                    public.territorio_estadistico.municipio_id,EXCLUDED.municipio_id)
                """, (m['id'] if m else None,))
        conn.commit()
    print(f'Catálogo sincronizado: {len(claves)} definiciones censales, '
          f'{censales} disponibilidades censales y {len(filas)} indicadores EIC.')

if __name__ == '__main__':
    sincronizar()
