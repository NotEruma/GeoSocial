"""API de valores de indicadores GeoSocial (etapa 5).

Consulta tablas de origen sin duplicar microdatos ni modificar el mapa actual.
Acceso restringido temporalmente a DATOS_IMPORTAR porque contiene estimaciones
EIC preliminares; separar permisos de lectura cuando exista una política de publicación.
"""
from fastapi import APIRouter, Depends, HTTPException, Query
from psycopg import sql

from app.core.auth import requerir_permiso
from app.core.cobertura import PREFIJOS_LOCALIDADES
from app.core.database import connect
from app.core.indicadores import INDICADORES
from app.core.permissions import Permiso

router = APIRouter(prefix="/api", tags=["Valores de indicadores"])


@router.get(
    "/indicadores/valores",
    dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))],
)
def consultar_valores(
    fuente: str = Query(..., pattern="^(censo|eic)$"),
    anio: int = Query(..., ge=1900, le=2100),
    indicador: str = Query(..., min_length=1, max_length=100),
    nivel: str = Query(..., pattern="^(municipio|ageb|manzana)$"),
    cvegeo: str | None = Query(None, min_length=1, max_length=32),
    limit: int = Query(10000, ge=1, le=10000),
):
    """Devuelve filas normalizadas, con metadatos y precisión cuando exista.

    Los niveles disponibles se consultan en el catálogo persistente.
    EIC 2025 solo permite resultados municipales, nunca valores por manzana.
    """
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT i.id AS indicador_id, i.clave, i.nombre, i.grupo,
                       i.unidad, i.descripcion, i.metodo_calculo,
                       i.columna_origen, d.id AS disponibilidad_id,
                       d.representacion, d.estado AS estado_disponibilidad,
                       cd.id AS conjunto_datos_id
                FROM public.indicador_disponibilidad d
                JOIN public.indicador_definicion i ON i.id = d.indicador_id
                JOIN public.conjunto_datos cd ON cd.id = d.conjunto_datos_id
                WHERE i.fuente_tipo = %s AND i.clave = %s
                  AND cd.anio_referencia = %s
                  AND d.nivel_geografico = %s AND i.activo = TRUE
                ORDER BY cd.id DESC
                """,
                (fuente, indicador, anio, nivel),
            )
            disponibilidades = cur.fetchall()
            if not disponibilidades:
                raise HTTPException(
                    status_code=404,
                    detail="No existe disponibilidad para esa fuente, año, indicador y nivel geográfico.",
                )
            if len(disponibilidades) > 1:
                raise HTTPException(
                    status_code=409,
                    detail="Hay varios conjuntos disponibles para la selección; se requiere especificar el conjunto.",
                )
            meta = disponibilidades[0]

            if fuente == "censo":
                if nivel not in ("ageb", "manzana") or meta["representacion"] != "poligonos":
                    raise HTTPException(422, "Este indicador censal no admite ese nivel.")
                columna = meta["columna_origen"]
                if not columna or columna != indicador or indicador not in INDICADORES:
                    raise HTTPException(422, "Columna censal no autorizada por el catálogo.")
                # El identificador es una columna validada; nunca interpolar SQL sin Identifier.
                consulta = sql.SQL("""
                    SELECT ug.cvegeo, dc.{columna} AS valor
                    FROM public.datos_censales dc
                    JOIN public.unidad_geografica ug
                      ON ug.id = dc.unidad_geografica_id
                    WHERE dc.conjunto_datos_id = %s
                      AND ug.tipo = %s
                      AND LEFT(ug.cvegeo, 9) = ANY(%s)
                      AND ug.geom IS NOT NULL
                      AND (%s::text IS NULL OR ug.cvegeo = %s)
                    ORDER BY ug.cvegeo
                    LIMIT %s
                """).format(columna=sql.Identifier(columna))
                cur.execute(
                    consulta,
                    (meta["conjunto_datos_id"], nivel, list(PREFIJOS_LOCALIDADES), cvegeo, cvegeo, limit),
                )
                filas = cur.fetchall()
                resultados = [
                    {
                        "cvegeo": r["cvegeo"],
                        "valor": float(r["valor"]) if r["valor"] is not None else None,
                        "estado": "importado",
                        "precision": None,
                        "nota": None,
                    }
                    for r in filas
                ]
            else:
                if nivel != "municipio" or meta["representacion"] != "resumen":
                    raise HTTPException(422, "La EIC solo tiene disponibilidad municipal.")
                # Los únicos resultados de EIC 2025 incorporados están en Coatzacoalcos.
                if cvegeo is not None and cvegeo != "30039":
                    raise HTTPException(404, "No se dispone de resultados EIC para ese municipio.")
                cur.execute(
                    """
                    SELECT cvegeo, porcentaje, estado, nota,
                           numerador_expandido, denominador_expandido,
                           registros_validos, error_estandar,
                           coeficiente_variacion, intervalo_inferior,
                           intervalo_superior
                    FROM public.indicadores_encuesta
                    WHERE indicador_id = %s AND conjunto_datos_id = %s
                      AND fuente = 'EIC 2025' AND anio = %s
                      AND cvegeo = '30039'
                    ORDER BY cvegeo
                    LIMIT %s
                    """,
                    (meta["indicador_id"], meta["conjunto_datos_id"], anio, limit),
                )
                filas = cur.fetchall()
                resultados = [
                    {
                        "cvegeo": r["cvegeo"],
                        "valor": float(r["porcentaje"]) if r["porcentaje"] is not None else None,
                        "estado": r["estado"],
                        "precision": {
                            "numerador_expandido": float(r["numerador_expandido"]) if r["numerador_expandido"] is not None else None,
                            "denominador_expandido": float(r["denominador_expandido"]) if r["denominador_expandido"] is not None else None,
                            "registros_validos": r["registros_validos"],
                            "error_estandar": float(r["error_estandar"]) if r["error_estandar"] is not None else None,
                            "coeficiente_variacion": float(r["coeficiente_variacion"]) if r["coeficiente_variacion"] is not None else None,
                            "intervalo_inferior": float(r["intervalo_inferior"]) if r["intervalo_inferior"] is not None else None,
                            "intervalo_superior": float(r["intervalo_superior"]) if r["intervalo_superior"] is not None else None,
                        },
                        "nota": r["nota"],
                    }
                    for r in filas
                ]

    return {
        "fuente": fuente,
        "anio": anio,
        "indicador": {
            "clave": meta["clave"],
            "nombre": meta["nombre"],
            "grupo": meta["grupo"],
            "unidad": meta["unidad"],
            "descripcion": meta["descripcion"],
            "metodo_calculo": meta["metodo_calculo"],
        },
        "nivel": nivel,
        "representacion": meta["representacion"],
        "estado_disponibilidad": meta["estado_disponibilidad"],
        "conjunto_datos_id": meta["conjunto_datos_id"],
        "total": len(resultados),
        "limit": limit,
        "resultados": resultados,
        "aviso": (
            "Estimaciones municipales EIC preliminares: no publicar ni desagregar "
            "a AGEB/manzana sin validación de precisión muestral."
            if fuente == "eic" else None
        ),
    }
