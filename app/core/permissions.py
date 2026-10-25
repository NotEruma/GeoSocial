from enum import Enum

class Rol(str, Enum):
    INVITADO = "invitado"
    USUARIO = "usuario"
    ADMINISTRADOR = "administrador"

class Permiso(str, Enum):
    # Consultas públicas
    MAPAS_CONSULTAR = "mapas.consultar"
    INDICADORES_CONSULTAR = "indicadores.consultar"
    ESTADISTICAS_CONSULTAR = "estadisticas.consultar"

    # Gestión de datos
    DATOS_IMPORTAR = "datos.importar"

    # Administración
    USUARIOS_GESTIONAR = "usuarios.gestionar"

# Configuración inicial, modificable posteriormente
PERMISOS_POR_ROL = {
    Rol.INVITADO: {
        Permiso.MAPAS_CONSULTAR,
        Permiso.INDICADORES_CONSULTAR,
        Permiso.ESTADISTICAS_CONSULTAR,
    },

    Rol.USUARIO: {
        Permiso.MAPAS_CONSULTAR,
        Permiso.INDICADORES_CONSULTAR,
        Permiso.ESTADISTICAS_CONSULTAR,
    },

    Rol.ADMINISTRADOR: set(Permiso),
}

def tiene_permiso(
    rol: Rol,
    permiso: Permiso
) -> bool:
    return permiso in PERMISOS_POR_ROL.get(rol, set())