from fastapi import APIRouter, HTTPException
from app.core.database import connect
from fastapi import Depends
from app.core.auth import requerir_permiso
from app.core.permissions import Permiso

router = APIRouter(
    prefix="/api/encuestas",
    tags=["Encuestas"]
)


@router.get(
    "/eic2025/indicadores",
    dependencies=[
        Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))
    ]
)
def consultar_indicadores_eic2025(
    cvegeo: str = "30039"
):
    if cvegeo != "30039":
        raise HTTPException(
            status_code=400,
            detail="Solo se admite el municipio 30039."
        )

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT
                    clave_indicador,
                    nombre_indicador,
                    grupo,
                    archivo_origen,
                    variable_origen,
                    porcentaje,
                    numerador_expandido,
                    denominador_expandido,
                    registros_validos,
                    error_estandar,
                    coeficiente_variacion,
                    intervalo_inferior,
                    intervalo_superior,
                    estado,
                    nota
                FROM public.indicadores_encuesta
                WHERE fuente = %s
                  AND anio = %s
                  AND cvegeo = %s
                ORDER BY grupo, nombre_indicador
                """,
                ("EIC 2025", 2025, cvegeo)
            )

            indicadores = cur.fetchall()

    return {
        "fuente": "Encuesta Intercensal 2025",
        "anio": 2025,
        "cvegeo": cvegeo,
        "total": len(indicadores),
        "indicadores": indicadores,
        "aviso": (
            "Resultados preliminares. "
            "Las estimaciones todavía no cuentan con "
            "medidas de precisión estadística."
        )
    }