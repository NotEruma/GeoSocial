from fastapi import APIRouter
from app.core.indicadores import INDICADORES

router = APIRouter(
    prefix="/api",
    tags=["Indicadores"]
)

@router.get("/indicadores")
def listar_indicadores():
    return [
        {
            "codigo": codigo,
            "nombre": nombre
        }
        for codigo, nombre in INDICADORES.items()
    ]