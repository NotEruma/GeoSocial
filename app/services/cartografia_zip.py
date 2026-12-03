import tempfile
import zipfile
from pathlib import Path, PurePosixPath
from app.services.catalogo_censal import (
    sincronizar_todos_catalogos_censales
)
from app.core.database import connect
from app.services.cartografia import CartografiaService

CAPAS = ("30a", "30m")
EXTENSIONES = (".shp", ".shx", ".dbf", ".prj", ".cpg")
OBLIGATORIAS = (".shp", ".shx", ".dbf", ".prj")
MAX_ZIP = 8 * 1024**3
MAX_EXTRAIDO = 12 * 1024**3
BLOQUE = 1024 * 1024


def importar_cartografia_zip(archivo, nombre: str) -> dict:
    if not nombre.lower().endswith(".zip"):
        raise ValueError(
            "Selecciona el paquete ZIP original de cartografía."
        )

    archivo.file.seek(0, 2)
    tamano_zip = archivo.file.tell()
    archivo.file.seek(0)

    if not 0 < tamano_zip <= MAX_ZIP:
        raise ValueError(
            "El ZIP está vacío o supera el límite de 8 GiB."
        )

    with tempfile.TemporaryDirectory(
        prefix="geosocial_cartografia_"
    ) as temporal:
        carpeta = Path(temporal)
        seleccionados = {}

        with zipfile.ZipFile(archivo.file, "r") as paquete:
            for info in paquete.infolist():
                if info.is_dir():
                    continue

                nombre_interno = info.filename.replace("\\", "/")
                ruta = PurePosixPath(nombre_interno)

                if (
                    len(ruta.parts) != 2
                    or ruta.parts[0] != "conjunto_de_datos"
                ):
                    continue

                nombre_archivo = ruta.name.lower()
                raiz = Path(nombre_archivo).stem
                extension = Path(nombre_archivo).suffix

                if raiz not in CAPAS or extension not in EXTENSIONES:
                    continue

                if info.flag_bits & 0x1:
                    raise ValueError(
                        f"Archivo cifrado no admitido: {nombre_archivo}"
                    )

                if nombre_archivo in seleccionados:
                    raise ValueError(
                        f"Archivo duplicado dentro del ZIP: {nombre_archivo}"
                    )

                if not info.file_size:
                    raise ValueError(
                        f"Archivo vacío: {nombre_archivo}"
                    )

                seleccionados[nombre_archivo] = info

            for capa in CAPAS:
                for extension in OBLIGATORIAS:
                    requerido = capa + extension
                    if requerido not in seleccionados:
                        raise ValueError(
                            f"Falta {requerido} en conjunto_de_datos/."
                        )

            total_declarado = sum(
                info.file_size for info in seleccionados.values()
            )

            if total_declarado > MAX_EXTRAIDO:
                raise ValueError(
                    "Las capas superan el límite de extracción de 12 GiB."
                )

            total_real = 0

            for nombre_archivo, info in seleccionados.items():
                destino = carpeta / nombre_archivo
                copiado = 0

                with paquete.open(info) as origen:
                    with destino.open("wb") as salida:
                        while bloque := origen.read(BLOQUE):
                            copiado += len(bloque)
                            total_real += len(bloque)

                            if (
                                copiado > info.file_size
                                or total_real > MAX_EXTRAIDO
                            ):
                                raise ValueError(
                                    "Se superó el límite de extracción."
                                )
                            
                            salida.write(bloque)

        return {
            "archivo": nombre,
            "estado": "completado",
            "srid": 4326,
            "cartografia_id": cartografia_id,
            "ageb": resultado_ageb,
            "manzana": resultado_manzana,
            "catalogo": catalogo,
            "total_actualizados": (
                resultado_ageb["importados"]
                + resultado_manzana["importados"]
            ),
        }

def listar_cartografias() -> list[dict]:
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""
                SELECT
                    id,
                    nombre,
                    fuente,
                    anio_marco,
                    archivo_original,
                    srid_destino,
                    total_ageb,
                    total_manzanas,
                    fecha_carga
                FROM public.cartografia_importacion
                ORDER BY fecha_carga DESC, id DESC
            """)
            return cur.fetchall()


def eliminar_cartografia(cartografia_id: int) -> dict | None:
    with connect() as conn:
        with conn.cursor() as cur:

            cur.execute("""
                SELECT id, nombre, archivo_original
                FROM public.cartografia_importacion
                WHERE id = %s
                FOR UPDATE
            """, (cartografia_id,))

            conjunto = cur.fetchone()

            if conjunto is None:
                return None

            cur.execute("""
                UPDATE public.unidad_geografica
                SET geom = NULL,
                    cartografia_importacion_id = NULL
                WHERE cartografia_importacion_id = %s
            """, (cartografia_id,))

            geometrías_eliminadas = cur.rowcount

            cur.execute("""
                DELETE FROM public.cartografia_importacion
                WHERE id = %s
            """, (cartografia_id,))
            catalogo = sincronizar_todos_catalogos_censales(cur)
            return {
                "id": cartografia_id,
                "nombre": conjunto["nombre"],
                "geometrias_eliminadas": geometrías_eliminadas,
                "archivo_original_conservado": True
            }

with connect() as conexion:
    with conexion.cursor() as cur:

        cur.execute("""
            INSERT INTO public.cartografia_importacion
                (clave, nombre, fuente, anio_marco,
                 archivo_original, srid_destino)
            VALUES (
                'inegi_veracruz_2020',
                'Marco Geoestadístico de Veracruz 2020',
                'INEGI',
                2020,
                %s,
                4326
            )
            ON CONFLICT (clave)
            DO UPDATE SET
                archivo_original = EXCLUDED.archivo_original,
                fecha_carga = NOW()
            RETURNING id
        """, (nombre,))

        cartografia_id = cur.fetchone()["id"]

        cur.execute("""
            UPDATE public.unidad_geografica
            SET geom = NULL,
                cartografia_importacion_id = NULL
            WHERE cartografia_importacion_id = %s
        """, (cartografia_id,))

        resultado_ageb = CartografiaService.importar_geometrias(
            "ageb",
            carpeta=carpeta,
            conexion=conexion,
            cartografia_id=cartografia_id,
        )

        resultado_manzana = CartografiaService.importar_geometrias(
            "manzana",
            carpeta=carpeta,
            conexion=conexion,
            cartografia_id=cartografia_id,
        )

        cur.execute("""
            UPDATE public.cartografia_importacion
            SET total_ageb = %s,
                total_manzanas = %s,
                fecha_carga = NOW()
            WHERE id = %s
        """, (
            resultado_ageb["importados"],
            resultado_manzana["importados"],
            cartografia_id,
        ))