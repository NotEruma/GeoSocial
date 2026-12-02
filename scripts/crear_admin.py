from pathlib import Path
import sys
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

load_dotenv(ROOT / ".env")

from app.services.usuarios import UsuarioService
from app.core.permissions import Rol

def main():
    nombre = "Geosocial"
    password = "Geosocial2026"

    existente = UsuarioService.obtener_por_nombre(nombre)

    if existente:
        print("La cuenta Geosocial ya existe.")
        print("ID:", existente["id"])
        print("No se realizaron cambios.")
        return

    usuario = UsuarioService.crear(
        nombre=nombre,
        email=None,
        password=password,
        rol=Rol.ADMINISTRADOR,
        debe_cambiar_password=True
    )

    print("Administrador inicial creado correctamente.")
    print("Usuario:", usuario["nombre"])
    print("Correo: Sin correo registrado")
    print("Rol:", usuario["rol"])
    print("Debe cambiar su contraseña al iniciar sesión.")

if __name__ == "__main__":
    main()