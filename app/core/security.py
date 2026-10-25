import os
from datetime import datetime, timedelta, timezone
import jwt
from jwt.exceptions import InvalidTokenError
from pwdlib import PasswordHash

password_hash = PasswordHash.recommended()

ALGORITHM = "HS256"
TOKEN_DURATION_MINUTES = 30

def hash_password(password: str) -> str:
    """Genera un hash seguro para almacenar en PostgreSQL."""
    return password_hash.hash(password)

def verify_password(
    password: str,
    stored_hash: str
) -> bool:
    """Comprueba una contraseña contra su hash."""
    try:
        return password_hash.verify(password, stored_hash)
    except (ValueError, TypeError):
        return False

def get_jwt_secret() -> str:
    """Obtiene la clave de firma desde el entorno."""
    secret = os.getenv("JWT_SECRET_KEY")

    if not secret or len(secret) < 32:
        raise RuntimeError(
            "JWT_SECRET_KEY debe tener al menos "
            "32 caracteres y estar configurada en .env"
        )

    return secret

def create_access_token(user_id: int) -> str:
    """Crea un token de acceso para un usuario."""
    now = datetime.now(timezone.utc)

    payload = {
        "sub": str(user_id),
        "iat": now,
        "exp": now + timedelta(
            minutes=TOKEN_DURATION_MINUTES
        ),
        "type": "access",
    }

    return jwt.encode(
        payload,
        get_jwt_secret(),
        algorithm=ALGORITHM
    )

def decode_access_token(token: str) -> int | None:
    """Valida un token y devuelve el ID del usuario."""
    try:
        payload = jwt.decode(
            token,
            get_jwt_secret(),
            algorithms=[ALGORITHM],
            options={"require": ["sub", "exp", "iat"]},
        )

        if payload.get("type") != "access":
            return None

        user_id = int(payload["sub"])

        return user_id if user_id > 0 else None

    except (InvalidTokenError, ValueError, TypeError):
        return None