from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, EmailStr
from app.core.auth import obtener_usuario_actual
from app.core.security import create_access_token
from app.services.usuarios import UsuarioService
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, EmailStr, Field
from psycopg.errors import UniqueViolation
from app.core.permissions import Permiso, Rol

from app.core.auth import (
    obtener_usuario_actual,
    requerir_permiso,
)

router = APIRouter(
    prefix="/api/auth",
    tags=["Autenticación"]
)

class LoginRequest(BaseModel):
    identificador: str = Field(min_length=1, max_length=254)
    password: str

@router.post("/login")
def login(datos: LoginRequest):

    usuario = UsuarioService.autenticar(
        identificador=datos.identificador,
        password=datos.password
    )

    if usuario is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Usuario, correo o contraseña incorrectos",
            headers={"WWW-Authenticate": "Bearer"},
        )

    token = create_access_token(usuario["id"])

    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_in": 1800,
    }

@router.get("/me")
def consultar_mi_perfil(
    usuario=Depends(obtener_usuario_actual)
):
    return {
        "id": usuario["id"],
        "nombre": usuario["nombre"],
        "email": usuario["email"],
        "rol": usuario["rol"],
        "activo": usuario["activo"],
    }

admin_router = APIRouter(
    prefix="/api/admin/usuarios",
    tags=["Administración - Usuarios"],
    dependencies=[
        Depends(
            requerir_permiso(Permiso.USUARIOS_GESTIONAR)
        )
    ]
)

class CrearUsuarioRequest(BaseModel):
    nombre: str = Field(min_length=1, max_length=150)
    email: EmailStr
    password: str = Field(min_length=12)
    rol: Rol = Rol.USUARIO

class CambiarRolRequest(BaseModel):
    rol: Rol

class CambiarEstadoRequest(BaseModel):
    activo: bool

@admin_router.get("")
def listar_usuarios():
    return UsuarioService.listar()

@admin_router.post("", status_code=201)
def crear_usuario(datos: CrearUsuarioRequest):

    if datos.rol == Rol.INVITADO:
        raise HTTPException(
            status_code=400,
            detail="No se crean cuentas de invitados"
        )

    try:
        usuario = UsuarioService.crear(
            nombre=datos.nombre,
            email=str(datos.email),
            password=datos.password,
            rol=datos.rol
        )
    except UniqueViolation:
        raise HTTPException(
            status_code=409,
            detail="Ya existe una cuenta con ese correo"
        ) from None

    return usuario

@admin_router.patch("/{usuario_id}/rol")
def actualizar_rol(
    usuario_id: int,
    datos: CambiarRolRequest
):
    try:
        usuario = UsuarioService.cambiar_rol(
            usuario_id,
            datos.rol
        )
    except ValueError as error:
        raise HTTPException(
            status_code=400,
            detail=str(error)
        ) from None

    if usuario is None:
        raise HTTPException(
            status_code=404,
            detail="Usuario no encontrado"
        )

    return usuario

@admin_router.patch("/{usuario_id}/estado")
def actualizar_estado(
    usuario_id: int,
    datos: CambiarEstadoRequest
):
    try:
        usuario = UsuarioService.cambiar_estado(
            usuario_id,
            datos.activo
        )
    except ValueError as error:
        raise HTTPException(
            status_code=400,
            detail=str(error)
        ) from None

    if usuario is None:
        raise HTTPException(
            status_code=404,
            detail="Usuario no encontrado"
        )

    return usuario
