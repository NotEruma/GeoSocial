"""Catálogo de indicadores persistente; contrato compatible con mapa.js etapa 3."""
from collections import OrderedDict
from fastapi import APIRouter
from app.core.database import connect

router = APIRouter(prefix='/api', tags=['Catálogo de indicadores'])


@router.get('/catalogo/indicadores')
def catalogo_indicadores():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('''
                SELECT i.fuente_tipo AS fuente,
                       cd.anio_referencia AS anio,
                       i.clave, i.nombre, i.grupo, i.unidad,
                       i.descripcion, i.metodo_calculo,
                       d.nivel_geografico AS nivel,
                       d.representacion, d.estado
                FROM public.indicador_disponibilidad d
                JOIN public.indicador_definicion i ON i.id = d.indicador_id
                JOIN public.conjunto_datos cd ON cd.id = d.conjunto_datos_id
                WHERE i.activo = TRUE
                  AND (
                       (i.fuente_tipo='censo' AND EXISTS (
                         SELECT 1 FROM public.datos_censales dc
                         WHERE dc.conjunto_datos_id=cd.id
                       ))
                       OR (i.fuente_tipo='eic' AND EXISTS (
                         SELECT 1 FROM public.indicadores_encuesta ie
                         WHERE ie.conjunto_datos_id=cd.id
                           AND ie.indicador_id=i.id
                           AND ie.cvegeo='30039'
                       ))
                       OR (i.fuente_tipo NOT IN ('censo','eic') AND EXISTS (
                         SELECT 1 FROM public.resultado_indicador ri
                         WHERE ri.disponibilidad_id=d.id
                       ))
                  )
                ORDER BY cd.anio_referencia, i.fuente_tipo, i.grupo, i.nombre,
                         d.nivel_geografico
            ''')
            filas = cur.fetchall()

    items = OrderedDict()
    for r in filas:
        k = (r['fuente'], int(r['anio']), r['clave'])
        if k not in items:
            items[k] = {
                'fuente': r['fuente'], 'anio': int(r['anio']),
                'clave': r['clave'], 'nombre': r['nombre'],
                'grupo': r['grupo'], 'unidad': r['unidad'],
                'descripcion': r['descripcion'],
                'metodo_calculo': r['metodo_calculo'],
                'niveles': [], 'representacion': r['representacion'],
                'estado': r['estado']
            }
        if r['nivel'] not in items[k]['niveles']:
            items[k]['niveles'].append(r['nivel'])
    return {'indicadores': list(items.values())}
