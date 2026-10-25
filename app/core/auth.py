from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from app.core.permissions import Rol, Permiso, tiene_permiso
from app.core.security import decode_access_token
from app.services.usuarios import UsuarioService

bearer_scheme = HTTPBearer(auto_error=False)

def obtener_usuario_actual(
    credentials: HTTPAuthorizationCredentials | None = Depends(
        bearer_scheme
    )
):
    """Obtiene el usuario autenticado desde su token."""

    if credentials is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Debes iniciar sesión",
            headers={"WWW-Authenticate": "Bearer"},
        )

    usuario_id = decode_access_token(credentials.credentials)

    if usuario_id is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token inválido o expirado",
            headers={"WWW-Authenticate": "Bearer"},
        )

    usuario = UsuarioService.obtener_por_id(usuario_id)

    if not usuario or not usuario["activo"]:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Usuario inexistente o desactivado",
            headers={"WWW-Authenticate": "Bearer"},
        )

    return usuario

def requerir_permiso(permiso: Permiso):
    """Genera una dependencia para autorizar una operación."""

    def verificar(
        usuario=Depends(obtener_usuario_actual)
    ):
        try:
            rol = Rol(usuario["rol"])
        except ValueError:
            raise HTTPException(
                status_code=403,
                detail="Rol no reconocido"
            ) from None

        if not tiene_permiso(rol, permiso):
            raise HTTPException(
                status_code=403,
                detail="No tienes permiso para esta operación"
            )

        return usuario

    return verificar