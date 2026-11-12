import argparse
import json
from pathlib import Path

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / ".env")

from app.core.database import connect


def importar_resumen(ruta_archivo: Path):
    with ruta_archivo.open(
        "r", encoding="utf-8"
    ) as archivo:
        datos = json.load(archivo)

    if datos.get("territorio") != "30039":
        raise ValueError(
            "El archivo no corresponde a Coatzacoalcos."
        )

    if datos.get("periodo") != 2025:
        raise ValueError(
            "El periodo no corresponde a EIC 2025."
        )

    indicadores = datos.get("indicadores")

    if not isinstance(indicadores, list) or not indicadores:
        raise ValueError(
            "El archivo no contiene indicadores."
        )

    with connect() as conn:
        with conn.cursor() as cur:
            for indicador in indicadores:
                cur.execute(
                    """
                    INSERT INTO indicadores_encuesta (
                        fuente,
                        anio,
                        cvegeo,
                        clave_indicador,
                        nombre_indicador,
                        grupo,
                        archivo_origen,
                        variable_origen,
                        numerador_expandido,
                        denominador_expandido,
                        registros_validos,
                        porcentaje,
                        estado,
                        nota
                    )
                    VALUES (
                        %s, %s, %s, %s,
                        %s, %s, %s, %s,
                        %s, %s, %s, %s,
                        'preliminar', %s
                    )
                    ON CONFLICT (
                        fuente,
                        anio,
                        cvegeo,
                        clave_indicador
                    )
                    DO UPDATE SET
                        nombre_indicador = EXCLUDED.nombre_indicador,
                        grupo = EXCLUDED.grupo,
                        archivo_origen = EXCLUDED.archivo_origen,
                        variable_origen = EXCLUDED.variable_origen,
                        numerador_expandido = EXCLUDED.numerador_expandido,
                        denominador_expandido = EXCLUDED.denominador_expandido,
                        registros_validos = EXCLUDED.registros_validos,
                        porcentaje = EXCLUDED.porcentaje,
                        estado = 'preliminar',
                        error_estandar = NULL,
                        coeficiente_variacion = NULL,
                        intervalo_inferior = NULL,
                        intervalo_superior = NULL,
                        nota = EXCLUDED.nota,
                        fecha_importacion = CURRENT_TIMESTAMP
                    """,
                    (
                        "EIC 2025",
                        2025,
                        "30039",
                        indicador["clave"],
                        indicador["nombre"],
                        indicador["grupo"],
                        indicador["archivo"],
                        indicador["variable"],
                        indicador["numerador_expandido"],
                        indicador["denominador_expandido"],
                        indicador["registros_validos"],
                        indicador["porcentaje_exploratorio"],
                        indicador.get("nota", ""),
                    )
                )

    print(
        f"Se registraron {len(indicadores)} "
        "indicadores preliminares."
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--archivo",
        type=Path,
        required=True
    )
    argumentos = parser.parse_args()
    importar_resumen(argumentos.archivo)
