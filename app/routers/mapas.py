from fastapi import APIRouter, HTTPException, Query
from psycopg import sql
from app.core.database import connect
from app.core.indicadores import INDICADORES
from app.core.cobertura import PREFIJOS_LOCALIDADES

router = APIRouter(
    prefix="/api",
    tags=["Mapas"]
)

@router.get("/mapa")
def consultar_mapa(
    indicador: str = "pobtot",
    nivel: str = Query(
        "ageb",
        pattern="^(ageb|manzana)$"
    ),
    anio: int = 2020,
    limit: int = Query(10000, ge=1, le=10000)
):
    if indicador not in INDICADORES:
        raise HTTPException(
            status_code=400,
            detail="Indicador no permitido"
        )

    consulta = sql.SQL("""
        SELECT
            ug.cvegeo,
            dc.{columna} AS valor,
            ST_AsGeoJSON(
                ST_Transform(ug.geom, 4326)
            )::jsonb AS geometry
        FROM datos_censales dc
        JOIN unidad_geografica ug
            ON ug.id = dc.unidad_geografica_id
        JOIN conjunto_datos cd
            ON cd.id = dc.conjunto_datos_id
        WHERE ug.tipo = %s
          AND cd.anio_referencia = %s
          AND LEFT(ug.cvegeo, 9) = ANY(%s)
          AND ug.geom IS NOT NULL
        ORDER BY ug.cvegeo
        LIMIT %s
    """).format(
        columna=sql.Identifier(indicador)
    )

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(consulta, (nivel, anio, list(PREFIJOS_LOCALIDADES), limit))
            registros = cur.fetchall()

    features = []

    for registro in registros:
        valor = registro["valor"]

        features.append({
            "type": "Feature",
            "geometry": registro["geometry"],
            "properties": {
                "cvegeo": registro["cvegeo"],
                "valor": float(valor) if valor is not None else None
            }
        })

    return {
        "type": "FeatureCollection",
        "features": features
    }