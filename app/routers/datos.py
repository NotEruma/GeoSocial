"""Importación desde CSV original y eliminación por conjunto: solo administradores."""
import logging
import csv
import os
from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, UploadFile
from psycopg.errors import ForeignKeyViolation

from app.core.auth import requerir_permiso
from app.core.permissions import Permiso
from app.services.datos_inegi import (
    importar_archivo_original, listar_conjuntos_censales, eliminar_conjunto_censal,
)

logger = logging.getLogger(__name__)
router = APIRouter(
    prefix='/api/admin/datos', tags=['Administración - Datos'],
)


@router.get('/conjuntos', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def conjuntos():
    return listar_conjuntos_censales()


@router.post('/inegi-2020', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def subir_inegi_2020(archivo: UploadFile = File(...), confirmar: bool = Form(False)):
    if not confirmar:
        raise HTTPException(400, 'Confirma la importación del CSV original')
    dsn = os.getenv('DATABASE_URL')
    if not dsn:
        raise HTTPException(503, 'Falta configurar DATABASE_URL')
    try:
        return importar_archivo_original(archivo, archivo.filename or '', dsn)
    except (ValueError, UnicodeError, csv.Error) as exc:
        raise HTTPException(422, str(exc)) from None
    except Exception:
        logger.exception('Falló la importación de INEGI 2020')
        raise HTTPException(500, 'No se pudo completar la importación. Revisa el servidor.') from None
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
