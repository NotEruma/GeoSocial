from fastapi import APIRouter
from app.core.database import connect

router = APIRouter(
    prefix="/api",
    tags=["Estadísticas"]
)

@router.get("/resumen")
def obtener_resumen():

    with connect() as conn:
        with conn.cursor() as cur:

            # Registros censales por nivel geográfico
            cur.execute("""
                SELECT
                    ug.tipo,
                    COUNT(*) AS cantidad
                FROM datos_censales dc
                JOIN unidad_geografica ug
                    ON ug.id = dc.unidad_geografica_id
                GROUP BY ug.tipo
                ORDER BY ug.tipo
            """)

            niveles = cur.fetchall()

            # Conjuntos de datos registrados
            cur.execute("""
                SELECT
                    f.siglas AS fuente,
                    cd.nombre,
                    cd.anio_referencia,
                    COUNT(dc.id) AS registros
                FROM conjunto_datos cd
                JOIN fuente f
                    ON f.id = cd.fuente_id
                LEFT JOIN datos_censales dc
                    ON dc.conjunto_datos_id = cd.id
                GROUP BY
                    cd.id,
                    f.siglas
                ORDER BY cd.id
            """)

            conjuntos = cur.fetchall()

    return {
        "niveles": niveles,
        "conjuntos": conjuntos
    }