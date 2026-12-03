from app.core.indicadores import INDICADORES

NOMBRES_CENSO = {
    "pobtot": "Población total",
    "pobfem": "Población femenina",
    "pobmas": "Población masculina",
    "p_60ymas": "Personas de 60 años y más",
    "p_60ymas_f": "Mujeres de 60 años y más",
    "p_60ymas_m": "Hombres de 60 años y más",
    "pob65_mas": "Personas de 65 años y más",
    "psinder": "Población sin afiliación a servicios de salud",
    "p_15ymas": "Población de 15 años y más",
    "p15ym_an": "Población de 15 años y más analfabeta",
    "p15ym_se": "Población de 15 años y más sin escolaridad",
    "p15pri_in": "Población de 15 años y más con primaria incompleta",
    "graproes": "Grado promedio de escolaridad",
    "pcon_disc": "Población con discapacidad",
    "vivparh_cv": "Viviendas particulares habitadas",
    "vph_pisoti": "Viviendas particulares habitadas con piso de tierra",
    "vph_s_elec": "Viviendas particulares habitadas sin electricidad",
    "vph_aguafv": "Viviendas particulares habitadas sin agua entubada",
    "vph_nodren": "Viviendas particulares habitadas sin drenaje",
    "vph_ndeaed": "Viviendas sin electricidad, agua ni drenaje",
    "p3a5_noa": "Población de 3 a 5 años que no asiste a la escuela",
    "p6a11_noa": "Población de 6 a 11 años que no asiste a la escuela",
    "p12a14noa": "Población de 12 a 14 años que no asiste a la escuela",
    "p15sec_in": "Población de 15 años y más con secundaria incompleta",
    "pder_ss": "Población derechohabiente de servicios de salud",
    "pcon_limi": "Población con limitación",
    "vph_1cuart": "Viviendas particulares habitadas con un cuarto",
    "pro_ocup_c": "Promedio de ocupantes por cuarto",
    "vph_sincint": "Viviendas sin computadora ni internet",
    "vph_inter": "Viviendas particulares habitadas con internet",
}

EDUCACION = {
    "p15ym_an", "p15ym_se", "p15pri_in", "graproes",
    "p3a5_noa", "p6a11_noa", "p12a14noa", "p15sec_in"
}

SALUD = {"psinder", "pder_ss", "pcon_disc", "pcon_limi"}
PROMEDIOS = {"graproes", "pro_ocup_c"}

def valor_fila(fila, columna, indice=0):
    try:
        return fila[columna]
    except (TypeError, KeyError):
        return fila[indice]

def grupo_censo(clave):
    if clave in EDUCACION:
        return "Educación"
    if clave in SALUD:
        return "Salud y discapacidad"
    if clave.startswith(("vph_", "viv")) or clave == "pro_ocup_c":
        return "Vivienda"
    return "Población"


def sincronizar_catalogo_censal(cur, conjunto_id):
    """
    Sincroniza exclusivamente los indicadores y disponibilidades
    del conjunto censal indicado.

    Debe ejecutarse dentro de la transacción de importación.
    """

    cur.execute("""
        SELECT column_name
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'datos_censales'
    """)

    columnas = {
    valor_fila(r, "column_name")
    for r in cur.fetchall()
    }
    claves = [c for c in INDICADORES if c in columnas]

    if not claves:
        raise RuntimeError(
            "No se encontraron columnas censales para sincronizar."
        )

    cur.execute("""
        SELECT DISTINCT ug.tipo AS nivel
        FROM public.datos_censales dc
        JOIN public.unidad_geografica ug
          ON ug.id = dc.unidad_geografica_id
        WHERE dc.conjunto_datos_id = %s
          AND ug.tipo IN ('ageb', 'manzana')
          AND ug.geom IS NOT NULL
    """, (conjunto_id,))

    niveles = sorted({
    valor_fila(r, "nivel")
    for r in cur.fetchall()
    })

    cur.execute("""
        DELETE FROM public.indicador_disponibilidad
        WHERE conjunto_datos_id = %s
    """, (conjunto_id,))

    disponibilidades = 0

    for clave in claves:
        nombre = NOMBRES_CENSO.get(
            clave,
            clave.replace("_", " ").capitalize()
        )

        unidad = (
            "promedio" if clave in PROMEDIOS
            else "viviendas" if clave.startswith(("vph_", "viv"))
            else "personas"
        )

        cur.execute("""
            INSERT INTO public.indicador_definicion
                (fuente_tipo, clave, nombre, grupo, unidad, columna_origen)
            VALUES ('censo', %s, %s, %s, %s, %s)
            ON CONFLICT (fuente_tipo, clave)
            DO UPDATE SET
                nombre = EXCLUDED.nombre,
                grupo = EXCLUDED.grupo,
                unidad = EXCLUDED.unidad,
                columna_origen = EXCLUDED.columna_origen
            RETURNING id
        """, (
            clave, nombre, grupo_censo(clave), unidad, clave
        ))

        indicador_id = valor_fila(
            cur.fetchone(),
            "id"
        )

        for nivel in niveles:
            cur.execute("""
                INSERT INTO public.indicador_disponibilidad
                    (indicador_id, conjunto_datos_id,
                     nivel_geografico, representacion, estado)
                VALUES (%s, %s, %s, 'poligonos', 'importado')
                ON CONFLICT (
                    indicador_id,
                    conjunto_datos_id,
                    nivel_geografico
                )
                DO UPDATE SET
                    representacion = EXCLUDED.representacion,
                    estado = EXCLUDED.estado
            """, (indicador_id, conjunto_id, nivel))

            disponibilidades += 1

    return {
        "indicadores": len(claves),
        "niveles": niveles,
        "disponibilidades": disponibilidades,
    }

def sincronizar_todos_catalogos_censales(cur):
    cur.execute("""
        SELECT DISTINCT conjunto_datos_id
        FROM public.datos_censales
        ORDER BY conjunto_datos_id
    """)

    conjuntos = [
    valor_fila(r, "conjunto_datos_id")
    for r in cur.fetchall()
    ]
    resultados = []

    for conjunto_id in conjuntos:
        resultados.append(
            sincronizar_catalogo_censal(cur, conjunto_id)
        )

    return {
        "conjuntos_sincronizados": len(conjuntos),
        "resultados": resultados,
    }
