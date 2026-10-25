import os
import psycopg
from fastapi import HTTPException
from psycopg.rows import dict_row

def connect():
    dsn = os.getenv("DATABASE_URL")

    if not dsn:
        raise HTTPException(
            status_code=503,
            detail="Falta DATABASE_URL en .env"
        )

    try:
        return psycopg.connect(
            dsn,
            row_factory=dict_row,
            connect_timeout=5
        )
    except psycopg.OperationalError:
        raise HTTPException(
            status_code=503,
            detail="No se pudo conectar a PostgreSQL"
        ) from None