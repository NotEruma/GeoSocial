"""Catálogo inicial EIC 2025. Códigos según eic2025_micro_fd.xlsx.

Estas definiciones producen tabulados preliminares ponderados. No deben
publicarse como estimaciones oficiales sin evaluar el diseño y precisión.
"""
from dataclasses import dataclass

@dataclass(frozen=True)
class Indicador:
    clave: str
    etiqueta: str
    archivo: str
    variable: str
    positivos: frozenset[str]
    validos: frozenset[str]
    grupo: str
    nota: str = ""

INDICADORES_EIC2025 = (
    Indicador('sin_electricidad', 'Viviendas sin electricidad', 'viviendas', 'ELECTRICIDAD', frozenset({'3'}), frozenset({'1','3'}), 'Vivienda'),
    Indicador('sin_agua_entubada', 'Viviendas sin agua entubada', 'viviendas', 'AGUA_ENTUBADA', frozenset({'3'}), frozenset({'1','2','3'}), 'Vivienda'),
    Indicador('sin_drenaje', 'Viviendas sin drenaje', 'viviendas', 'DRENAJE', frozenset({'5'}), frozenset({'1','2','3','4','5'}), 'Vivienda'),
    Indicador('piso_tierra', 'Viviendas con piso de tierra', 'viviendas', 'PISOS', frozenset({'1'}), frozenset({'1','2','3'}), 'Vivienda'),
    Indicador('sin_sanitario', 'Viviendas sin taza de baño ni letrina', 'viviendas', 'SERSAN', frozenset({'3'}), frozenset({'1','2','3'}), 'Vivienda'),
    Indicador('sin_internet', 'Viviendas sin internet', 'viviendas', 'INTERNET', frozenset({'8'}), frozenset({'7','8'}), 'Vivienda'),
    Indicador('sin_comida', 'Viviendas que se quedaron sin comida por falta de recursos (3 meses)', 'viviendas', 'ALIMENTACION', frozenset({'1'}), frozenset({'1','3'}), 'Alimentación'),
    Indicador('desplazamiento_inseguridad', 'Viviendas con desplazamiento reportado por inseguridad', 'viviendas', 'DESP_INSEGURIDAD', frozenset({'1'}), frozenset({'1','2'}), 'Movilidad'),
    Indicador('desplazamiento_catastrofes', 'Viviendas con desplazamiento reportado por catástrofes', 'viviendas', 'DESP_CATASTROFES', frozenset({'3'}), frozenset({'3','4'}), 'Movilidad'),
    Indicador('dificultad_grave_caminar', 'Personas con mucha dificultad o imposibilidad para caminar', 'personas', 'DIS_CAMINAR', frozenset({'3','4'}), frozenset({'1','2','3','4'}), 'Discapacidad'),
    Indicador('analfabetismo_15mas', 'Personas de 15 años o más que no saben leer y escribir un recado', 'personas', 'ALFABET', frozenset({'3'}), frozenset({'1','3'}), 'Educación', 'Denominador: personas >=15 años con respuesta válida.'),
    Indicador('inasistencia_6a14', 'Personas de 6 a 14 años que no asisten a la escuela', 'personas', 'ASISTEN', frozenset({'3'}), frozenset({'1','3'}), 'Educación', 'Grupo 6-14 definido para este tabulado; no equivale por sí solo al rezago educativo oficial.'),
)
