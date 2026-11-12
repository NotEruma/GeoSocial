from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from app.core.permissions import Rol, Permiso, tiene_permiso
from app.core.security import decode_access_token
from app.services.usuarios import UsuarioService
from fastapi import Depends, HTTPException, Request, status

bearer_scheme = HTTPBearer(auto_error=False)


def obtener_usuario_actual(
    request: Request,
    credentials: HTTPAuthorizationCredentials | None = Depends(
        bearer_scheme
    )
):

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

    if usuario.get("debe_cambiar_password", False):
        rutas_permitidas = {
            "/api/auth/me",
            "/api/mi-perfil",
            "/api/mi-perfil/clave",
        }

        if request.url.path not in rutas_permitidas:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=(
                    "Debes cambiar tu contraseña temporal "
                    "antes de continuar"
                ),
            )

    return usuario

def requerir_permiso(permiso: Permiso):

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