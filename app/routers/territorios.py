from fastapi import APIRouter, HTTPException, Query
from app.core.database import connect
from app.core.indicadores import INDICADORES
from app.core.cobertura import PREFIJOS_LOCALIDADES

router = APIRouter(
    prefix="/api/territorios",
    tags=["Territorios"]
)

@router.get("")
def consultar_territorios(
    nivel: str = Query(
        "ageb",
        pattern="^(localidad|ageb|manzana)$"
    ),
    indicador: str = "pobtot",
    anio: int = 2020,
    limit: int = Query(100, ge=1, le=500),
    offset: int = Query(0, ge=0),
):
    if indicador not in INDICADORES:
        raise HTTPException(
            status_code=400,
            detail="Indicador no permitido"
        )

    columna = indicador

    consulta = f"""
        SELECT
            ug.cvegeo,
            ug.tipo,
            dc.{columna} AS valor,
            dc.estados_especiales ->> %s AS marca,
            (ug.geom IS NOT NULL) AS tiene_geometria,
            cd.anio_referencia
        FROM datos_censales dc
        JOIN unidad_geografica ug
            ON ug.id = dc.unidad_geografica_id
        JOIN conjunto_datos cd
            ON cd.id = dc.conjunto_datos_id
        WHERE ug.tipo = %s
          AND cd.anio_referencia = %s
          AND LEFT(ug.cvegeo, 9) = ANY(%s)
        ORDER BY ug.cvegeo
        LIMIT %s OFFSET %s
    """

    with connect() as conn:
        with conn.cursor() as cur: 
            cur.execute(
                consulta,
                (
                    columna.upper(),
                    nivel,
                    anio,
                    list(PREFIJOS_LOCALIDADES),
                    limit,
                    offset
                )
            )
            resultados = cur.fetchall()

    return {
        "datos": resultados,
        "nivel": nivel,
        "indicador": indicador,
        "anio": anio
    }