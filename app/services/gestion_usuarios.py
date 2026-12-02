from app.core.database import connect
from app.core.security import hash_password, verify_password

class GestionUsuariosService:
    @staticmethod
    def actualizar_basicos(usuario_id: int, nombre: str, email: str | None):
        email = email.strip().lower() if email and email.strip() else None

        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    UPDATE public.usuario
                    SET nombre = %s, email = %s
                    WHERE id = %s
                    RETURNING id, nombre, email, rol, activo, creado_en
                    """,
                    (nombre.strip(), email, usuario_id),
                )
                return cur.fetchone()

    @staticmethod
    def cambiar_clave_propia(usuario_id: int, actual: str, nueva: str) -> bool:
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT password_hash FROM public.usuario WHERE id=%s AND activo=TRUE FOR UPDATE",
                    (usuario_id,),
                )
                usuario = cur.fetchone()
                if not usuario or not verify_password(actual, usuario["password_hash"]):
                    return False
                cur.execute(
                """
                UPDATE public.usuario
                SET password_hash = %s,
                    debe_cambiar_password = FALSE
                WHERE id = %s
                """,
                (hash_password(nueva), usuario_id)
            )
                return True

@staticmethod
def editar_perfil_propio(
    usuario_id: int,
    nombre: str,
    email: str | None,
    password_actual: str
):
    """Actualiza el perfil; exige contraseña para cambiar el correo."""

    email = email.strip().lower() if email and email.strip() else None

    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT email, password_hash
                FROM public.usuario
                WHERE id = %s AND activo = TRUE
                FOR UPDATE
                """,
                (usuario_id,),
            )

            anterior = cur.fetchone()

            if anterior is None:
                return None

            email_anterior = anterior["email"] or ""
            email_nuevo = email or ""

            if (
                email_anterior.lower() != email_nuevo.lower()
                and not verify_password(
                    password_actual,
                    anterior["password_hash"]
                )
            ):
                raise ValueError(
                    "La contraseña actual no es correcta"
                )

            cur.execute(
                """
                UPDATE public.usuario
                SET nombre = %s, email = %s
                WHERE id = %s
                RETURNING id, nombre, email, rol, activo, creado_en
                """,
                (nombre.strip(), email, usuario_id),
            )

            return cur.fetchone()