# app/core/cobertura.py
ENTIDAD = "30"
MUNICIPIO = "039"

LOCALIDADES_URBANAS = {
    "0001": "Coatzacoalcos",
    "0021": "Allende",
    "0043": "Mundo Nuevo",
    "0142": "Lomas de Barrillas",
    "0147": "Ciudad Olmeca",
    "0170": "Puerto Esmeralda",
    "0178": "Villa San Martín",
}

PREFIJOS_LOCALIDADES = tuple(
    f"{ENTIDAD}{MUNICIPIO}{localidad}"
    for localidad in LOCALIDADES_URBANAS
)
