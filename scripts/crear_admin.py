from getpass import getpass
from pathlib import Path
import sys

from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

load_dotenv(ROOT / ".env")

from app.services.usuarios import UsuarioService
from app.core.permissions import Rol

def main():
    print("=== GeoSocial: Crear administrador ===")

    email = input("Correo del administrador: ").strip()
    nombre = input("Nombre: ").strip()

    password = getpass("Contraseña: ")
    confirmacion = getpass("Confirmar contraseña: ")

    if password != confirmacion:
        print("Error: las contraseñas no coinciden.")
        return

    if len(password) < 12:
        print("Error: utiliza al menos 12 caracteres.")
        return

    if UsuarioService.obtener_por_email(email):
        print("Error: ya existe una cuenta con ese correo.")
        return

    usuario = UsuarioService.crear(
        nombre=nombre,
        email=email,
        password=password,
        rol=Rol.ADMINISTRADOR
    )

    print("\nAdministrador creado correctamente.")
    print("ID:", usuario["id"])
    print("Correo:", usuario["email"])

if __name__ == "__main__":
    main()