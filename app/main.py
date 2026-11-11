from pathlib import Path
from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from app.routers import (
    sistema,
    territorios,
    mapas,
    importaciones,
    indicadores,
    resumen,
    usuarios,
    datos,
)

ROOT = Path(__file__).resolve().parents[1]

load_dotenv(ROOT / ".env")

app = FastAPI(
    title="GeoSocial",
    version="0.1.0",
    description="Sistema de Información Geográfica y Social"
)

app.include_router(sistema.router)
app.include_router(territorios.router)
app.include_router(mapas.router)
app.include_router(importaciones.router)
app.include_router(indicadores.router)
app.include_router(resumen.router)
app.include_router(datos.router)
app.include_router(usuarios.router)
app.include_router(usuarios.admin_router)

app.mount(
    "/static",
    StaticFiles(directory=ROOT / "app" / "static"),
    name="static"
)

@app.get("/", include_in_schema=False)
def index():
    return FileResponse(
        ROOT / "app" / "static" / "index.html"
    )