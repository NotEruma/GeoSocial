import re
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from psycopg.errors import UniqueViolation
from app.core.auth import obtener_usuario_actual, requerir_permiso
from app.core.permissions import Permiso, Rol
from app.services.usuarios import UsuarioService
from app.services.gestion_usuarios import GestionUsuariosService
import secrets
from typing import Literal

router = APIRouter(prefix="/api", tags=["Usuarios y gestión"])


def validar_email(email: str | None) -> str | None:
    if email is None or not email.strip():
        return None

    email = email.strip().lower()

    if len(email) > 254 or not re.fullmatch(
        r"[^\s@]+@[^\s@]+\.[^\s@]+", email
    ):
        raise HTTPException(422, "Correo electrónico no válido")

    return email

class Registro(BaseModel):
    nombre: str = Field(min_length=3, max_length=32)
    email: str | None = Field(default=None, max_length=254)
    rol: Rol = Rol.USUARIO

    modo_password: Literal["generada", "manual"] = "generada"
    password: str | None = Field(
        default=None,
        min_length=12,
        max_length=128
    )

class DatosBasicos(BaseModel):
    nombre: str = Field(min_length=3, max_length=32)
    email: str | None = Field(default=None, max_length=254)

class CambioRol(BaseModel):
    rol: Rol

class CambioEstado(BaseModel):
    activo: bool

class CambioClave(BaseModel):
    password_actual: str
    password_nueva: str = Field(min_length=12, max_length=128)

@router.get("/mi-perfil")
def mi_perfil(usuario=Depends(obtener_usuario_actual)):
    # UsuarioService no expone el hash.
    return UsuarioService.obtener_por_id(usuario["id"])

class EdicionPerfil(BaseModel):
    nombre: str = Field(min_length=3, max_length=32)
    email: str | None = Field(default=None, max_length=254)
    password_actual: str = ""

@router.patch("/mi-perfil")
def editar_mi_perfil(datos: EdicionPerfil, usuario=Depends(obtener_usuario_actual)):
    if not datos.nombre.strip():
        raise HTTPException(422, "El nombre no puede estar vacío")
    try:
        actualizado = GestionUsuariosService.editar_perfil_propio(
            usuario["id"], datos.nombre, validar_email(datos.email), datos.password_actual
        )
    except UniqueViolation:
        raise HTTPException(409, "El nombre de usuario o correo ya está registrado") from None
    except ValueError as exc:
        raise HTTPException(400, str(exc)) from None
    if actualizado is None:
        raise HTTPException(404, "Usuario no encontrado")
    return actualizado

@router.patch("/mi-perfil/clave")
def cambiar_mi_clave(datos: CambioClave, usuario=Depends(obtener_usuario_actual)):
    if datos.password_actual == datos.password_nueva:
        raise HTTPException(422, "La nueva contraseña debe ser diferente")
    if not GestionUsuariosService.cambiar_clave_propia(
        usuario["id"], datos.password_actual, datos.password_nueva
    ):
        raise HTTPException(400, "La contraseña actual no es correcta")
    return {"mensaje": "Contraseña actualizada"}

_admin = [Depends(requerir_permiso(Permiso.USUARIOS_GESTIONAR))]

@router.get("/admin/gestion-usuarios", dependencies=_admin)
def listar():
    return UsuarioService.listar()

@router.post(
    "/admin/gestion-usuarios",
    status_code=201,
    dependencies=_admin
)

def registrar(datos: Registro):
    if datos.rol == Rol.INVITADO:
        raise HTTPException(422, "Los invitados no requieren cuenta")

    if not datos.nombre.strip():
        raise HTTPException(422, "El nombre no puede estar vacío")

    if datos.modo_password == "generada":
        password = secrets.token_urlsafe(18)
    else:
        password = datos.password

        if not password or len(password) < 12:
            raise HTTPException(
                422,
                "La contraseña inicial debe tener al menos 12 caracteres"
            )

    try:
        nuevo = UsuarioService.crear(
            nombre=datos.nombre.strip(),
            email=validar_email(datos.email),
            password=password,
            rol=datos.rol,
            debe_cambiar_password=True,
        )
    except UniqueViolation:
        raise HTTPException(409, "El correo ya está registrado") from None
    except ValueError as exc:
        raise HTTPException(422, str(exc)) from None

    return {
        **nuevo,
        "password_temporal": (
            password if datos.modo_password == "generada" else None
        ),
    }

@router.patch("/admin/gestion-usuarios/{usuario_id}", dependencies=_admin)
def editar(usuario_id: int, datos: DatosBasicos):
    if not datos.nombre.strip():
        raise HTTPException(422, "El nombre no puede estar vacío")
    try:
        result = GestionUsuariosService.actualizar_basicos(
            usuario_id, datos.nombre, validar_email(datos.email)
        )
    except UniqueViolation:
        raise HTTPException(409, "El nombre de usuario o correo ya está registrado") from None
    if result is None:
        raise HTTPException(404, "Usuario no encontrado")
    return result

@router.patch("/admin/gestion-usuarios/{usuario_id}/rol", dependencies=_admin)
def cambiar_rol(usuario_id: int, datos: CambioRol, admin=Depends(obtener_usuario_actual)):
    if datos.rol == Rol.INVITADO:
        raise HTTPException(422, "Los invitados no requieren cuenta")
    if usuario_id == admin["id"]:
        raise HTTPException(409, "No puedes cambiar tu propio rol")
    try:
        result = UsuarioService.cambiar_rol(usuario_id, datos.rol)
    except ValueError as exc:
        raise HTTPException(409, str(exc)) from None
    if result is None:
        raise HTTPException(404, "Usuario no encontrado")
    return result

@router.patch("/admin/gestion-usuarios/{usuario_id}/estado", dependencies=_admin)
def cambiar_estado(usuario_id: int, datos: CambioEstado, admin=Depends(obtener_usuario_actual)):
    if usuario_id == admin["id"] and not datos.activo:
        raise HTTPException(409, "No puedes desactivar tu propia cuenta")
    try:
        result = UsuarioService.cambiar_estado(usuario_id, datos.activo)
    except ValueError as exc:
        raise HTTPException(409, str(exc)) from None
    if result is None:
        raise HTTPException(404, "Usuario no encontrado")
    return result