"""Abre archivos CSV requeridos desde un ZIP, sin extraer rutas arbitrarias."""
from contextlib import contextmanager, ExitStack
from pathlib import PurePosixPath
from tempfile import SpooledTemporaryFile
from zipfile import ZipFile, BadZipFile, LargeZipFile
import stat

from fastapi import UploadFile

MAX_ZIP_BYTES = 2 * 1024**3
MAX_CSV_BYTES = 2 * 1024**3
BLOQUE = 1024**2


@contextmanager
def csv_desde_zip(paquete: UploadFile, esperados: dict[str, str]):
    """Devuelve UploadFile por clave con nombres CSV controlados por servidor.

    `esperados`: p.ej. {'viviendas': 'Viviendas.csv'}.
    Acepta CSV en subdirectorios del ZIP, pero no escribe en esas rutas.
    """
    if not (paquete.filename or '').lower().endswith('.zip'):
        raise ValueError('El archivo seleccionado debe ser ZIP.')

    archivo = paquete.file
    archivo.seek(0, 2)
    longitud = archivo.tell()
    archivo.seek(0)
    if not 0 < longitud <= MAX_ZIP_BYTES:
        raise ValueError('El ZIP está vacío o supera el límite de 2 GiB.')

    try:
        with ZipFile(archivo, 'r') as zipf, ExitStack() as pila:
            nombres = {clave: nombre.casefold() for clave, nombre in esperados.items()}
            encontrados = {}
            infos = zipf.infolist()
            if len(infos) > 10000:
                raise ValueError('El ZIP contiene demasiadas entradas.')
            for info in infos:
                if info.is_dir():
                    continue
                ruta = info.filename.replace('\\', '/')
                partes = PurePosixPath(ruta).parts
                # Incluso sin extraer rutas, rechazamos nombres sospechosos.
                if ruta.startswith('/') or '..' in partes or '\x00' in ruta:
                    raise ValueError('El ZIP contiene una ruta no permitida.')
                base = PurePosixPath(ruta).name.casefold()
                for clave, objetivo in nombres.items():
                    if base != objetivo:
                        continue
                    if clave in encontrados:
                        raise ValueError(f'El ZIP tiene más de un archivo {esperados[clave]}.')
                    if info.flag_bits & 1:
                        raise ValueError('No se admiten archivos CSV cifrados.')
                    modo = info.external_attr >> 16
                    if stat.S_IFMT(modo) == stat.S_IFLNK:
                        raise ValueError('No se admiten enlaces simbólicos en el ZIP.')
                    if not 0 < info.file_size <= MAX_CSV_BYTES:
                        raise ValueError(f'{esperados[clave]} está vacío o excede 2 GiB.')
                    encontrados[clave] = info

            faltantes = [esperados[c] for c in esperados if c not in encontrados]
            if faltantes:
                raise ValueError('Faltan CSV en el ZIP: ' + ', '.join(faltantes))

            salidas = {}
            for clave, nombre in esperados.items():
                temporal = pila.enter_context(SpooledTemporaryFile(max_size=8 * 1024**2, mode='w+b'))
                bytes_leidos = 0
                with zipf.open(encontrados[clave], 'r') as entrada:
                    while fragmento := entrada.read(BLOQUE):
                        bytes_leidos += len(fragmento)
                        if bytes_leidos > MAX_CSV_BYTES:
                            raise ValueError(f'{nombre} excede 2 GiB descomprimido.')
                        temporal.write(fragmento)
                if bytes_leidos != encontrados[clave].file_size:
                    raise ValueError(f'Tamaño inconsistente en {nombre}.')
                temporal.seek(0)
                salidas[clave] = UploadFile(file=temporal, filename=nombre)
            yield salidas
    except (BadZipFile, LargeZipFile, EOFError, RuntimeError) as exc:
        raise ValueError('ZIP inválido, incompleto o no compatible.') from exc
