import os
import sys
import logging
from pathlib import Path
from fastapi import APIRouter, Header, HTTPException
from pydantic import BaseModel
from fastapi import Depends
from app.core.auth import requerir_permiso
from app.core.permissions import Permiso

ROOT = Path(__file__).resolve().parents[2]

sys.path.insert(0, str(ROOT / "scripts"))
from scripts.importar_inegi_2020 import import_data

router = APIRouter(
    prefix="/api/admin",
    tags=["Administración - Importaciones"]
)

logger = logging.getLogger(__name__)

class ImportRequest(BaseModel):
    confirmar: bool = False

@router.post("/importar-inegi")
def importar_inegi(
    payload: ImportRequest,
    usuario=Depends(
        requerir_permiso(Permiso.DATOS_IMPORTAR)
    )
):

    if not payload.confirmar:
        raise HTTPException(
            status_code=400,
            detail="Debes confirmar la importación"
        )

    archivo_csv = (
        ROOT / "data" /
        "inegi_coatzacoalcos_2020_seleccion.csv"
    )

    if not archivo_csv.is_file():
        raise HTTPException(
            status_code=404,
            detail="No se encontró el CSV de INEGI"
        )

    dsn = os.getenv("DATABASE_URL")

    if not dsn:
        raise HTTPException(
            status_code=503,
            detail="No se configuró DATABASE_URL"
        )

    try:
        import_data(dsn, archivo_csv)

    except Exception:
        logger.exception("Error durante la importación de INEGI")
        raise HTTPException(
            status_code=500,
            detail="Error de importación. Revisa la terminal."
        ) from None

    return {
        "mensaje": "Importación finalizada",
        "archivo": archivo_csv.name
    }