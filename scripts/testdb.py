import os

import psycopg
from dotenv import load_dotenv

load_dotenv()

config = {
    "host": os.getenv("DB_HOST"),
    "port": os.getenv("DB_PORT"),
    "dbname": os.getenv("DB_NAME"),
    "user": os.getenv("DB_USER"),
    "password": os.getenv("DB_PASSWORD"),
}

with psycopg.connect(**config) as conexion:
    with conexion.cursor() as cursor:
        cursor.execute(
            "SELECT current_database(), PostGIS_Version()"
        )
        database, postgis = cursor.fetchone()

        print("Conexión exitosa")
        print("Base de datos:", database)
        print("PostGIS:", postgis)
