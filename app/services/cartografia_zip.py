import tempfile
import zipfile
from pathlib import Path, PurePosixPath

from app.core.database import connect
from app.services.cartografia import CartografiaService

CAPAS = ("30a", "30m")
EXTENSIONES = (".shp", ".shx", ".dbf", ".prj", ".cpg")
OBLIGATORIAS = (".shp", ".shx", ".dbf", ".prj")

# Límites de seguridad para las capas seleccionadas.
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

                # Solo aceptamos las capas del directorio oficial.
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

            # No usamos extractall(): solamente leemos
            # los archivos necesarios y controlamos su tamaño.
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

        # Una sola transacción para AGEB y manzanas.
        with connect() as conexion:
            resultado_ageb = CartografiaService.importar_geometrias(
                "ageb",
                carpeta=carpeta,
                conexion=conexion,
            )

            resultado_manzana = CartografiaService.importar_geometrias(
                "manzana",
                carpeta=carpeta,
                conexion=conexion,
            )

        return {
            "archivo": nombre,
            "estado": "completado",
            "srid": 4326,
            "ageb": resultado_ageb,
            "manzana": resultado_manzana,
            "total_actualizados": (
                resultado_ageb["importados"]
                + resultado_manzana["importados"]
            ),
        }
