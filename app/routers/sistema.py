from fastapi import APIRouter
from app.core.database import connect

router = APIRouter(
    prefix="/api",
    tags=["Sistema"]
)

@router.get("/salud")
def salud():
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("SELECT current_database(), current_user")
            resultado = cur.fetchone()

    return {
        "estado": "conectado",
        "base_datos": resultado["current_database"],
        "usuario": resultado["current_user"]
    }