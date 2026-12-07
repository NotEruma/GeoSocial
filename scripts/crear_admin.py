from pathlib import Path
import sys
import getpass
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

load_dotenv(ROOT / ".env")

from app.services.usuarios import UsuarioService
from app.core.permissions import Rol


def main():
    nombre = "Geosocial"

    existente = UsuarioService.obtener_por_nombre(nombre)

    if existente:
        print("La cuenta Geosocial ya existe.")
        print("ID:", existente["id"])
        print("No se realizaron cambios.")
        return

    password = getpass.getpass(
        "Define la contraseña inicial del administrador: "
    )
    confirmar = getpass.getpass(
        "Confirma la contraseña: "
    )

    if not password:
        raise ValueError("La contraseña no puede estar vacía.")

    if password != confirmar:
        raise ValueError("Las contraseñas no coinciden.")

    usuario = UsuarioService.crear(
        nombre=nombre,
        password=password,
        email=None,
        rol=Rol.ADMINISTRADOR,
        debe_cambiar_password=True,
    )

    print("\nAdministrador inicial creado correctamente.")
    print("Usuario:", usuario["nombre"])
    print("Correo: Sin correo registrado")
    print("Rol:", usuario["rol"])
    print("Debe cambiar su contraseña al iniciar sesión.")


if __name__ == "__main__":
    main()