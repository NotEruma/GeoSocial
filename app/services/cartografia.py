
from pathlib import Path
import shapefile
from app.core.database import connect
from pyproj import CRS, Transformer
from shapely.geometry import shape, MultiPolygon, Polygon
from shapely.ops import transform

ROOT = Path(__file__).resolve().parents[2]

CARTOGRAFIA = ROOT / "cartografia" / "inegi_2020"

CAPAS = {
    "ageb": "30a.shp",
    "manzana": "30m.shp",
}

PREFIJO_LOCALIDAD = "300390001"

class CartografiaService:

    @staticmethod
    def obtener_claves_shapefile(nivel: str) -> set[str]:
  
        if nivel not in CAPAS:
            raise ValueError("Nivel geográfico no válido")

        archivo = CARTOGRAFIA / CAPAS[nivel]

        if not archivo.is_file():
            raise FileNotFoundError(
                f"No se encontró: {archivo}"
            )
        claves = set()

        with shapefile.Reader(
            str(archivo),
            encoding="latin-1"
        ) as shp:

            campos = [
                campo[0]
                for campo in shp.fields[1:]
            ]

            if "CVEGEO" not in campos:
                raise ValueError(
                    "El Shapefile no contiene CVEGEO"
                )

            for registro in shp.iterRecords():
                clave = str(
                    registro["CVEGEO"]
                ).strip()

                if clave.startswith(PREFIJO_LOCALIDAD):
                    claves.add(clave)

        return claves

    @staticmethod
    def obtener_claves_bd(nivel: str) -> set[str]:

        if nivel not in CAPAS:
            raise ValueError("Nivel geográfico no válido")

        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT cvegeo
                    FROM unidad_geografica
                    WHERE tipo = %s
                      AND cvegeo LIKE %s
                    """,
                    (nivel, PREFIJO_LOCALIDAD + "%")
                )
                registros = cur.fetchall()

        return {
            str(registro["cvegeo"]).strip()
            for registro in registros
        }

    @classmethod
    def validar_correspondencias(cls, nivel: str):
        """Compara claves INEGI y PostgreSQL."""

        claves_mapa = cls.obtener_claves_shapefile(nivel)
        claves_bd = cls.obtener_claves_bd(nivel)

        coincidencias = claves_mapa & claves_bd
        sin_geometria = claves_bd - claves_mapa
        sin_datos = claves_mapa - claves_bd

        return {
            "nivel": nivel,
            "registros_bd": len(claves_bd),
            "poligonos_inegi": len(claves_mapa),
            "coincidencias": len(coincidencias),
            "sin_geometria": sorted(sin_geometria),
            "sin_datos_censales": sorted(sin_datos),
        }


    @classmethod
    def importar_geometrias(cls, nivel: str):
        """Importa geometrías verificadas al PostGIS."""

        if nivel not in CAPAS:
            raise ValueError("Nivel geográfico no válido")

        archivo = CARTOGRAFIA / CAPAS[nivel]
        archivo_prj = archivo.with_suffix(".prj")

        if not archivo.is_file() or not archivo_prj.is_file():
            raise FileNotFoundError(
                "Falta el archivo SHP o su archivo PRJ"
            )

        wkt_origen = archivo_prj.read_text(
            encoding="utf-8-sig"
        )
        crs_origen = CRS.from_wkt(wkt_origen)

        transformador = Transformer.from_crs(
            crs_origen,
            CRS.from_epsg(4326),
            always_xy=True
        )

        validacion = cls.validar_correspondencias(nivel)

        if validacion["sin_datos_censales"]:
            raise ValueError(
                "Existen geometrías sin correspondencia. "
                "Revisa la validación antes de importar."
            )

        claves_bd = cls.obtener_claves_bd(nivel)
        importados = 0

        with shapefile.Reader(
            str(archivo),
            encoding="latin-1"
        ) as shp:
            with connect() as conn:
                with conn.cursor() as cur:

                    for indice, registro in enumerate(
                        shp.iterRecords()
                    ):
                        clave = str(
                            registro["CVEGEO"]
                        ).strip()

                        if clave not in claves_bd:
                            continue

                        geometria = shape(
                            shp.shape(indice).__geo_interface__
                        )

                        geometria = transform(
                            transformador.transform,
                            geometria
                        )

                        if geometria.is_empty or not geometria.is_valid:
                            raise ValueError(
                                f"Geometría inválida: {clave}"
                            )

                        if isinstance(geometria, Polygon):
                            geometria = MultiPolygon(
                                [geometria]
                            )

                        if not isinstance(geometria, MultiPolygon):
                            raise ValueError(
                                f"Geometría no poligonal: {clave}"
                            )

                        cur.execute("""
                            UPDATE unidad_geografica
                            SET geom = ST_SetSRID(
                                ST_GeomFromWKB(%s),
                                4326
                            ),
                            anio_marco = 2020
                            WHERE cvegeo = %s
                              AND tipo = %s
                        """, (
                            bytes(geometria.wkb),
                            clave,
                            nivel
                        ))

                        if cur.rowcount != 1:
                            raise ValueError(
                                f"Clave duplicada o ausente: {clave}"
                            )

                        importados += 1
        return {
            "nivel": nivel,
            "importados": importados,
            "sin_geometria": validacion["sin_geometria"],
            "srid_destino": 4326,
        }