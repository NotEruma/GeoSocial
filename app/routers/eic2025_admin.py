"""Ruta de carga EIC 2025 protegida con el permiso actual de GeoSocial."""
import csv
import logging

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile

from app.core.auth import requerir_permiso
from app.core.permissions import Permiso
from app.services.eic2025_carga import importar_csv_eic2025

logger = logging.getLogger(__name__)
router = APIRouter(prefix='/api/admin/datos', tags=['Administración - EIC 2025'])


@router.post('/eic-2025', dependencies=[Depends(requerir_permiso(Permiso.DATOS_IMPORTAR))])
def subir_eic2025(
    viviendas: UploadFile = File(...),
    personas: UploadFile = File(...),
    confirmar: bool = Form(False),
):
    if not confirmar:
        raise HTTPException(400, 'Debes confirmar la actualización EIC 2025.')
    try:
        return importar_csv_eic2025(viviendas, personas)
    except (ValueError, UnicodeError, csv.Error) as exc:
        raise HTTPException(422, str(exc)) from None
    except Exception:
        logger.exception('Error al actualizar EIC 2025')
        raise HTTPException(500, 'No se completó la importación EIC 2025.') from None
    finally:
        viviendas.file.close()
        personas.file.close()
