from app.core.database import connect
from app.core.security import hash_password, verify_password
from app.core.permissions import Rol

class UsuarioService:
    @staticmethod
    def obtener_por_nombre(nombre: str):
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, nombre, email, rol, activo
                    FROM public.usuario
                    WHERE LOWER(BTRIM(nombre)) = LOWER(BTRIM(%s))
                    """,
                    (nombre.strip(),)
                )
                return cur.fetchone()
        
    @staticmethod
    def obtener_por_id(usuario_id: int):
        """Busca un usuario por su identificador."""
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, nombre, email, rol,
                    activo, creado_en, debe_cambiar_password
                    FROM public.usuario
                    WHERE id = %s
                    """,
                    (usuario_id,)
                )
                return cur.fetchone()

    @staticmethod
    def obtener_por_email(email: str):
        """Consulta un usuario sin exponer su hash."""
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, nombre, email, rol,
                           activo, creado_en
                    FROM usuario
                    WHERE LOWER(email) = LOWER(%s)
                    """,
                    (email.strip(),)
                )
                return cur.fetchone()

    @staticmethod
    def crear(
        nombre: str,
        password: str,
        email: str | None = None,
        rol: Rol = Rol.USUARIO,
        debe_cambiar_password: bool = False
    ):
        """Registra un nuevo usuario."""
        if rol == Rol.INVITADO:
            raise ValueError(
                "Los invitados no necesitan una cuenta."
            )

        nombre = nombre.strip()
        email = email.strip().lower() if email and email.strip() else None

        if not nombre:
            raise ValueError("El nombre de usuario es obligatorio.")

        password_segura = hash_password(password)

        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    INSERT INTO public.usuario
                        (nombre, email, password_hash, rol,
                        activo, creado_en, debe_cambiar_password)
                    VALUES (%s, %s, %s, %s, TRUE, NOW(), %s)
                    RETURNING id, nombre, email, rol,
                            activo, creado_en, debe_cambiar_password
                    """,
                    (
                        nombre,
                        email,
                        password_segura,
                        rol.value,
                        debe_cambiar_password,
                    )
                )
                return cur.fetchone()

    @staticmethod
    def autenticar(identificador: str, password: str):
        identificador = identificador.strip()

        if not identificador:
            return None

        with connect() as conn:
            with conn.cursor() as cur:

                if "@" in identificador:
                    cur.execute(
                        """
                        SELECT id, nombre, email,
                               password_hash, rol, activo
                        FROM public.usuario
                        WHERE LOWER(email) = LOWER(%s)
                        """,
                        (identificador,)
                    )
                else:
                    cur.execute(
                        """
                        SELECT id, nombre, email,
                               password_hash, rol, activo
                        FROM public.usuario
                        WHERE LOWER(BTRIM(nombre)) = LOWER(%s)
                        """,
                        (identificador,)
                    )

                usuario = cur.fetchone()

        if not usuario or not usuario["activo"]:
            return None

        if not verify_password(password, usuario["password_hash"]):
            return None

        usuario.pop("password_hash", None)
        return usuario

    @staticmethod
    def listar():
        """Obtiene los usuarios registrados."""
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT id, nombre, email, rol,
                           activo, creado_en
                    FROM usuario
                    ORDER BY id
                    """
                )
                return cur.fetchall()

    @staticmethod
    def cambiar_rol(usuario_id: int, rol: Rol):
        if rol == Rol.INVITADO:
            raise ValueError(
                "Los invitados no necesitan una cuenta"
            )

        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT pg_advisory_xact_lock(482910)"
                )

                cur.execute("""
                    SELECT id, rol, activo
                    FROM usuario
                    WHERE id = %s
                    FOR UPDATE
                """, (usuario_id,))

                actual = cur.fetchone()

                if actual is None:
                    return None

                if (
                    actual["rol"] == Rol.ADMINISTRADOR.value
                    and actual["activo"]
                    and rol != Rol.ADMINISTRADOR
                ):
                    cur.execute("""
                        SELECT COUNT(*) AS total
                        FROM usuario
                        WHERE rol = 'administrador'
                          AND activo = TRUE
                    """)
                    total = cur.fetchone()["total"]

                    if total <= 1:
                        raise ValueError(
                            "No puedes cambiar el rol "
                            "del último administrador activo"
                        )

                cur.execute("""
                    UPDATE usuario
                    SET rol = %s
                    WHERE id = %s
                    RETURNING id, nombre, email, rol, activo
                """, (rol.value, usuario_id))

                return cur.fetchone()

    @staticmethod
    def cambiar_estado(usuario_id: int, activo: bool):
        with connect() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    "SELECT pg_advisory_xact_lock(482910)"
                )

                cur.execute("""
                    SELECT id, rol, activo
                    FROM usuario
                    WHERE id = %s
                    FOR UPDATE
                """, (usuario_id,))

                actual = cur.fetchone()

                if actual is None:
                    return None

                if (
                    actual["rol"] == Rol.ADMINISTRADOR.value
                    and actual["activo"]
                    and not activo
                ):
                    cur.execute("""
                        SELECT COUNT(*) AS total
                        FROM usuario
                        WHERE rol = 'administrador'
                          AND activo = TRUE
                    """)
                    total = cur.fetchone()["total"]

                    if total <= 1:
                        raise ValueError(
                            "No puedes desactivar al último "
                            "administrador activo"
                        )

                cur.execute("""
                    UPDATE usuario
                    SET activo = %s
                    WHERE id = %s
                    RETURNING id, nombre, email, rol, activo
                """, (activo, usuario_id))

                return cur.fetchone()