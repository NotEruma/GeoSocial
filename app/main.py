from pathlib import Path
import os
import sys
from app.core.indicadores import INDICADORES
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Header, Query
from fastapi.responses import FileResponse
from pydantic import BaseModel
import psycopg
from app.core.database import connect
from app.routers import sistema, territorios, mapas

ROOT = Path(__file__).resolve().parents[1]
load_dotenv(ROOT / '.env')

app = FastAPI(title='GeoSocial', version='0.1.0')

from app.routers import (
    sistema,
    territorios,
    mapas,
    importaciones,
    indicadores,
    resumen,
    usuarios,
)

app.include_router(sistema.router)
app.include_router(territorios.router)
app.include_router(mapas.router)
app.include_router(importaciones.router)
app.include_router(indicadores.router)
app.include_router(resumen.router)
app.include_router(usuarios.router)
app.include_router(usuarios.admin_router)

@app.get('/')
def index():
    return FileResponse(ROOT / 'app/static/index.html')