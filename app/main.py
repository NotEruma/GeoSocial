from pathlib import Path
import os
from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.responses import FileResponse
from fastapi.staticfiles import StaticFiles

from app.routers import (
    sistema,
    territorios,
    mapas,
    indicadores,
    resumen,
    usuarios,
    datos,
    encuestas,
    eic2025_admin,
    catalogo,
    valores_indicadores,
    gestion_usuarios,
)

ROOT = Path(__file__).resolve().parents[1]

ENV_FILE = Path(
    os.environ.get("GEOSOCIAL_ENV_FILE", ROOT / ".env")
)

load_dotenv(ENV_FILE)

app = FastAPI(
    title="GeoSocial",
    version="0.1.0",
    description="Sistema de Información Geográfica y Social"
)

app.include_router(sistema.router)
app.include_router(territorios.router)
app.include_router(mapas.router)
app.include_router(indicadores.router)
app.include_router(resumen.router)
app.include_router(datos.router)
app.include_router(usuarios.router)
app.include_router(usuarios.admin_router)
app.include_router(encuestas.router)
app.include_router(eic2025_admin.router)
app.include_router(catalogo.router)
app.include_router(valores_indicadores.router)
app.include_router(gestion_usuarios.router)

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