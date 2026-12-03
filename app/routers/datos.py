import logging
import csv
import os
import zipfile
from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from psycopg.errors import ForeignKeyViolation
from app.core.auth import requerir_permiso
from app.core.permissions import Permiso
from app.services.cartografia_zip import importar_cartografia_zip
from app.services.archivos_comprimidos import csv_desde_zip
from app.services.datos_inegi import (
    importar_archivo_original, listar_conjuntos_censales, eliminar_conjunto_censal,
)
from app.services.cartografia_zip import (
    importar_cartografia_zip,
    listar_cartografias,
    eliminar_cartografia,
)

logger = logging.getLogger(__name__)
router = APIRouter(prefix='/api/admin/datos', tags=['Administración - Datos'])

@router.get(
    "/cartografia",
    dependencies=[
        Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))
    ]
)
def obtener_cartografias():
    return listar_cartografias()


@router.delete(
    "/cartografia/{cartografia_id}",
    dependencies=[
        Depends(requerir_permiso(Permiso.DATOS_ELIMINAR))
    ]
)
def borrar_cartografia(
    cartografia_id: int,
    confirmar: bool = Query(False)
):
    if not confirmar:
        raise HTTPException(
            400,
            "Debes confirmar la eliminación de la cartografía."
        )

    resultado = eliminar_cartografia(cartografia_id)

    if resultado is None:
        raise HTTPException(
            404,
            "No existe esa importación cartográfica."
        )

    return resultado

@router.get('/conjuntos', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def conjuntos():
    return listar_conjuntos_censales()

@router.post('/inegi-2020', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def subir_inegi_2020(archivo: UploadFile = File(...), confirmar: bool = Form(False)):
    if not confirmar:
        raise HTTPException(400, 'Confirma la importación del archivo original')
    dsn = os.getenv('DATABASE_URL')
    if not dsn:
        raise HTTPException(503, 'Falta configurar DATABASE_URL')
    try:
        nombre = archivo.filename or ''
        if nombre.lower().endswith('.zip'):
            with csv_desde_zip(archivo, {'censo': 'RESAGEBURB_30CSV20.csv'}) as archivos:
                csv_original = archivos['censo']
                return importar_archivo_original(csv_original, csv_original.filename, dsn)
        if nombre.lower().endswith('.csv'):
            return importar_archivo_original(archivo, nombre, dsn)
        raise ValueError('Selecciona el CSV original o RESAGEBURB_30_2020_csv.zip.')
    except (ValueError, UnicodeError, csv.Error) as exc:
        raise HTTPException(422, str(exc)) from None
    except Exception:
        logger.exception('Falló la importación de INEGI 2020')
        raise HTTPException(500, 'No se pudo completar la importación. Revisa el servidor.') from None
    finally:
        archivo.file.close()

@router.post(
    "/cartografia-2020",
    dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))]
)
def subir_cartografia_2020(
    archivo: UploadFile = File(...),
    confirmar: bool = Form(False)
):
    if not confirmar:
        raise HTTPException(
            400,
            "Debes confirmar la actualización de cartografía."
        )

    try:
        return importar_cartografia_zip(
            archivo,
            archivo.filename or ""
        )

    except (
        ValueError,
        zipfile.BadZipFile,
        zipfile.LargeZipFile,
    ) as exc:
        raise HTTPException(422, str(exc)) from None

    except Exception:
        logger.exception("Error al importar la cartografía")
        raise HTTPException(
            500,
            "No se pudo importar la cartografía. Revisa el servidor."
        ) from None

    finally:
        archivo.file.close()

@router.delete('/conjuntos/{conjunto_id}', dependencies=[Depends(requerir_permiso(Permiso.DATOS_ELIMINAR))])
def borrar_conjunto(conjunto_id: int, confirmar: bool = Query(False)):
    if not confirmar:
        raise HTTPException(400, 'Debes confirmar la eliminación')
    try:
        respuesta = eliminar_conjunto_censal(conjunto_id)
    except ForeignKeyViolation:
        raise HTTPException(409, 'El conjunto tiene dependencias adicionales; no se eliminó') from None
    if respuesta is None:
        raise HTTPException(404, 'No existe ese conjunto censal')
    return respuesta
