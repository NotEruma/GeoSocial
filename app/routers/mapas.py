from fastapi import APIRouter, HTTPException, Query
from psycopg import sql
from app.core.database import connect
from app.core.indicadores import INDICADORES
from app.core.cobertura import PREFIJOS_LOCALIDADES
from bisect import bisect_left, bisect_right
from math import ceil, isfinite

router = APIRouter(
    prefix="/api",
    tags=["Mapas"]
)

@router.get("/mapa")
def consultar_mapa(
    indicador: str = "",
    nivel: str = Query("ageb", pattern="^(ageb|manzana)$"),
    anio: int = 2020,
    limit: int = Query(10000, ge=1, le=10000),
):
    if indicador and indicador not in INDICADORES:
        raise HTTPException(400, "Indicador no permitido")

    if anio != 2020:
        raise HTTPException(422, "La cartografía censal disponible corresponde a 2020.")

    expresion_valor = (
        sql.SQL("dc.{}").format(sql.Identifier(indicador))
        if indicador
        else sql.SQL("NULL::numeric")
    )

    columnas = sql.SQL(", ").join(
        sql.SQL("dc.{}").format(sql.Identifier(clave))
        for clave in INDICADORES
    )

    consulta = sql.SQL("""
        SELECT
            ug.cvegeo,
            {valor} AS valor,
            {columnas},
            ST_AsGeoJSON(
                ST_Transform(ug.geom, 4326)
            )::jsonb AS geometry
        FROM public.datos_censales dc
        JOIN public.unidad_geografica ug
          ON ug.id = dc.unidad_geografica_id
        JOIN public.conjunto_datos cd
          ON cd.id = dc.conjunto_datos_id
        WHERE ug.tipo = %s
          AND cd.anio_referencia = %s
          AND LEFT(ug.cvegeo, 9) = ANY(%s)
          AND ug.geom IS NOT NULL
        ORDER BY ug.cvegeo
        LIMIT %s
    """).format(
        valor=expresion_valor,
        columnas=columnas,
    )

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                consulta,
                (nivel, anio, list(PREFIJOS_LOCALIDADES), limit),
            )
            registros = cur.fetchall()

    features = []

    for registro in registros:
        valor = registro["valor"]

        valores = {
            clave: (
                float(registro[clave])
                if registro[clave] is not None
                else None
            )
            for clave in INDICADORES
        }

        features.append({
            "type": "Feature",
            "geometry": registro["geometry"],
            "properties": {
                "cvegeo": registro["cvegeo"],
                "valor": (
                    float(valor) if valor is not None else None
                ),
                "indicadores": valores,
            },
        })

    return {
        "type": "FeatureCollection",
        "features": features,
    }

@router.get("/mapa/concentracion")
def consultar_concentracion(nivel: str = Query("ageb", pattern="^(ageb|manzana)$")):
    """Ranking exploratorio sin geometrías, comparable con los percentiles del mapa."""
    claves = [
        "psinder", "pcon_disc", "p15ym_an", "vph_aguafv",
        "vph_nodren", "vph_s_elec", "vph_pisoti", "vph_sincint"
    ]
    faltantes = [clave for clave in claves if clave not in INDICADORES]
    if faltantes:
        raise HTTPException(500, f"Indicadores no definidos: {faltantes}")

    columnas = sql.SQL(", ").join(
        sql.SQL("dc.{}").format(sql.Identifier(clave)) for clave in claves
    )
    consulta = sql.SQL("""
        SELECT ug.cvegeo, {columnas}
        FROM public.datos_censales dc
        JOIN public.unidad_geografica ug ON ug.id = dc.unidad_geografica_id
        JOIN public.conjunto_datos cd ON cd.id = dc.conjunto_datos_id
        WHERE ug.tipo = %s
          AND cd.anio_referencia = 2020
          AND LEFT(ug.cvegeo, 9) = ANY(%s)
          AND ug.geom IS NOT NULL
        ORDER BY ug.cvegeo
        LIMIT 10000
    """).format(columnas=columnas)

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(consulta, (nivel, list(PREFIJOS_LOCALIDADES)))
            registros = cur.fetchall()

    def valido(valor):
        return valor is not None and isfinite(float(valor)) and float(valor) >= 0
    distribuciones = {
        clave: sorted(float(r[clave]) for r in registros if valido(r[clave]))
        for clave in claves
    }
    minimo = ceil(len(claves) * 0.7)
    evaluados = []

    for r in registros:
        percentiles = []
        for clave in claves:
            valor = r[clave]
            serie = distribuciones[clave]
            if not valido(valor) or not serie:
                continue
            valor = float(valor)
            izquierda = bisect_left(serie, valor)
            derecha = bisect_right(serie, valor)
            medio = (izquierda + derecha - 1) / 2
            percentil = 100 * medio / (len(serie) - 1) if len(serie) > 1 else 50
            percentiles.append(percentil)

        if len(percentiles) < minimo:
            continue

        evaluados.append({
            "cvegeo": r["cvegeo"],
            "puntuacion": round(sum(percentiles) / len(percentiles), 3),
            "indicadores_con_dato": len(percentiles)
        })

    evaluados.sort(key=lambda r: (-r["puntuacion"], r["cvegeo"]))
    return {
        "nivel": nivel,
        "anio": 2020,
        "indicadores": claves,
        "unidades_evaluadas": len(evaluados),
        "unidades_con_geometria": len(registros),
        "minimo_indicadores": minimo,
        "ranking": evaluados[:7],
        "metodo": "Promedio de percentiles por indicador con rango medio para empates; no es índice validado de vulnerabilidad."
    }