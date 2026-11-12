"""Control preliminar EIC 2025 (sin cargar microdatos a PostgreSQL).

Uso:
  python scripts/resumen_eic2025.py --viviendas /ruta/Viviendas.csv \\
    --personas /ruta/Personas.csv --salida resumen_eic2025.json

Genera proporciones expandidas sencillas; NO calcula errores estándar ni
coeficientes de variación, por lo que no son resultados publicables.
"""
import argparse
import csv
import json
import sys
from collections import Counter
from pathlib import Path

# Se ejecuta desde raíz del repositorio GeoSocial.
from app.services.eic2025_indicadores import INDICADORES_EIC2025

CVE_ENT = '30'
CVE_MUN = '039'


def filas_csv(ruta):
    with Path(ruta).open('r', encoding='utf-8-sig', newline='') as f:
        lector = csv.DictReader(f)
        if not lector.fieldnames:
            raise ValueError(f'Archivo sin cabecera: {ruta}')
        requeridas = {'CVE_ENT', 'CVE_MUN', 'FACTOR', 'COBERTURA'}
        faltan = requeridas - set(lector.fieldnames)
        if faltan:
            raise ValueError(f'Columnas faltantes en {ruta}: {sorted(faltan)}')
        yield from lector


def porcentaje(n, d):
    return round(n / d * 100, 4) if d else None


def calcular(rutas):
    resultado = {'aviso': 'TABULADOS EXPLORATORIOS, NO PUBLICABLES: sin estimación de precisión muestral',
                 'territorio': '30039', 'periodo': 2025, 'archivos': {}, 'indicadores': []}
    conteos = {i.clave: {'numerador_expandido': 0, 'denominador_expandido': 0,
                         'registros_validos': 0} for i in INDICADORES_EIC2025}
    for archivo, ruta in rutas.items():
        inds = [i for i in INDICADORES_EIC2025 if i.archivo == archivo]
        totales = Counter()
        for r in filas_csv(ruta):
            totales['filas_archivo'] += 1
            if r['CVE_ENT'].zfill(2) != CVE_ENT or r['CVE_MUN'].zfill(3) != CVE_MUN:
                continue
            totales['registros_municipio'] += 1
            cobertura = r['COBERTURA'].strip()
            totales['cobertura_' + cobertura] += 1
            if cobertura == '3':
                totales['muestra_insuficiente'] += 1
            try:
                factor = int(r['FACTOR'])
            except (ValueError, TypeError):
                totales['factor_invalido'] += 1
                continue
            if factor <= 0:
                totales['factor_invalido'] += 1
                continue
            for i in inds:
                dato = r.get(i.variable, '').strip()
                if i.clave == 'analfabetismo_15mas':
                    try: edad = int(r.get('EDAD', ''))
                    except ValueError: continue
                    if not 15 <= edad <= 130: continue
                elif i.clave == 'inasistencia_6a14':
                    try: edad = int(r.get('EDAD', ''))
                    except ValueError: continue
                    if not 6 <= edad <= 14: continue
                if dato not in i.validos:
                    continue
                c = conteos[i.clave]
                c['registros_validos'] += 1
                c['denominador_expandido'] += factor
                if dato in i.positivos:
                    c['numerador_expandido'] += factor
        resultado['archivos'][archivo] = dict(totales)
        campos = {i.variable for i in inds} | ({'EDAD'} if archivo == 'personas' else set())
        # Validar encabezados incluso cuando no hay filas del municipio.
        with Path(ruta).open('r', encoding='utf-8-sig', newline='') as f:
            encabezado = set(next(csv.reader(f)))
        faltan = campos - encabezado
        if faltan:
            raise ValueError(f'Faltan variables del diccionario en {ruta}: {sorted(faltan)}')
    for i in INDICADORES_EIC2025:
        c = conteos[i.clave]
        resultado['indicadores'].append({'clave': i.clave, 'nombre': i.etiqueta,
            'grupo': i.grupo, 'archivo': i.archivo, 'variable': i.variable,
            **c, 'porcentaje_exploratorio': porcentaje(c['numerador_expandido'], c['denominador_expandido']),
            'nota': i.nota})
    return resultado


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--viviendas', type=Path, required=True)
    p.add_argument('--personas', type=Path, required=True)
    p.add_argument('--salida', type=Path, required=True)
    args = p.parse_args()
    resultado = calcular({'viviendas': args.viviendas, 'personas': args.personas})
    args.salida.parent.mkdir(parents=True, exist_ok=True)
    args.salida.write_text(json.dumps(resultado, ensure_ascii=False, indent=2), encoding='utf-8')
    print('Municipio 30039:')
    for archivo, t in resultado['archivos'].items():
        print(f"  {archivo}: {t.get('registros_municipio', 0)} registros")
        if t.get('muestra_insuficiente', 0):
            print('  ATENCIÓN: COBERTURA=3; revisar publicación de estimaciones.', file=sys.stderr)
    for i in resultado['indicadores']:
        print(f"  {i['clave']}: {i['porcentaje_exploratorio']}% (válidos={i['registros_validos']})")
    print(f'Resumen preliminar guardado en: {args.salida}')

if __name__ == '__main__':
    main()
