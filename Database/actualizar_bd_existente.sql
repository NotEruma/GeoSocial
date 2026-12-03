-- GeoSocial: migración idempotente para instalaciones existentes.
-- Ejecutar con un usuario administrador de la base. Hacer respaldo antes.
-- No elimina ni reemplaza información existente.

BEGIN;

-- 1. Administración de cartografía.
CREATE TABLE IF NOT EXISTS public.cartografia_importacion (
    id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    clave VARCHAR(80) NOT NULL UNIQUE,
    nombre TEXT NOT NULL,
    fuente VARCHAR(100) NOT NULL,
    anio_marco SMALLINT NOT NULL,
    archivo_original TEXT,
    srid_destino INTEGER NOT NULL DEFAULT 4326,
    total_ageb INTEGER NOT NULL DEFAULT 0,
    total_manzanas INTEGER NOT NULL DEFAULT 0,
    fecha_carga TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.unidad_geografica
    ADD COLUMN IF NOT EXISTS cartografia_importacion_id BIGINT;

-- No duplica una FK si ya existe otra equivalente con distinto nombre.
DO $$
DECLARE
    v_attnum SMALLINT;
BEGIN
    SELECT attnum INTO v_attnum
    FROM pg_attribute
    WHERE attrelid = 'public.unidad_geografica'::regclass
      AND attname = 'cartografia_importacion_id'
      AND NOT attisdropped;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint c
        WHERE c.conrelid = 'public.unidad_geografica'::regclass
          AND c.contype = 'f'
          AND c.confrelid = 'public.cartografia_importacion'::regclass
          AND c.conkey = ARRAY[v_attnum]::SMALLINT[]
    ) THEN
        ALTER TABLE public.unidad_geografica
            ADD CONSTRAINT fk_unidad_geografica_cartografia_importacion
            FOREIGN KEY (cartografia_importacion_id)
            REFERENCES public.cartografia_importacion(id)
            ON DELETE SET NULL;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_unidad_geografica_cartografia_importacion
    ON public.unidad_geografica(cartografia_importacion_id);

-- 2. Catálogo base de indicadores. No crea conjuntos ni disponibilidades.
INSERT INTO public.indicador_definicion (
    fuente_tipo, clave, nombre, grupo, descripcion,
    unidad, metodo_calculo, columna_origen, activo
)
VALUES
('censo', 'pobtot', 'Población total', 'Población', '', 'personas', '', 'pobtot', TRUE),
('censo', 'p_60ymas', 'Personas de 60 años y más', 'Población', '', 'personas', '', 'p_60ymas', TRUE),
('censo', 'psinder', 'Población sin afiliación a servicios de salud', 'Salud y discapacidad', '', 'personas', '', 'psinder', TRUE),
('censo', 'p15ym_an', 'Población de 15 años y más analfabeta', 'Educación', '', 'personas', '', 'p15ym_an', TRUE),
('censo', 'pcon_disc', 'Población con discapacidad', 'Salud y discapacidad', '', 'personas', '', 'pcon_disc', TRUE),
('censo', 'vph_aguafv', 'Viviendas particulares habitadas sin agua entubada', 'Vivienda', '', 'viviendas', '', 'vph_aguafv', TRUE),
('censo', 'vph_nodren', 'Viviendas particulares habitadas sin drenaje', 'Vivienda', '', 'viviendas', '', 'vph_nodren', TRUE),
('censo', 'vph_s_elec', 'Viviendas particulares habitadas sin electricidad', 'Vivienda', '', 'viviendas', '', 'vph_s_elec', TRUE),
('censo', 'vph_pisoti', 'Viviendas particulares habitadas con piso de tierra', 'Vivienda', '', 'viviendas', '', 'vph_pisoti', TRUE),
('censo', 'vph_sincint', 'Viviendas sin computadora ni internet', 'Vivienda', '', 'viviendas', '', 'vph_sincint', TRUE),
('eic', 'analfabetismo_15mas', 'Personas de 15 años o más que no saben leer y escribir un recado', 'Educación', 'Denominador: personas >=15 años con respuesta válida.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'ALFABET', TRUE),
('eic', 'desplazamiento_catastrofes', 'Viviendas con desplazamiento reportado por catástrofes', 'Movilidad', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'DESP_CATASTROFES', TRUE),
('eic', 'desplazamiento_inseguridad', 'Viviendas con desplazamiento reportado por inseguridad', 'Movilidad', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'DESP_INSEGURIDAD', TRUE),
('eic', 'dificultad_grave_caminar', 'Personas con mucha dificultad o imposibilidad para caminar', 'Discapacidad', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'DIS_CAMINAR', TRUE),
('eic', 'inasistencia_6a14', 'Personas de 6 a 14 años que no asisten a la escuela', 'Educación', 'Grupo 6-14 definido para este tabulado; no equivale por sí solo al rezago educativo oficial.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'ASISTEN', TRUE),
('eic', 'piso_tierra', 'Viviendas con piso de tierra', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'PISOS', TRUE),
('eic', 'sin_agua_entubada', 'Viviendas sin agua entubada', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'AGUA_ENTUBADA', TRUE),
('eic', 'sin_comida', 'Viviendas que se quedaron sin comida por falta de recursos (3 meses)', 'Alimentación', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'ALIMENTACION', TRUE),
('eic', 'sin_drenaje', 'Viviendas sin drenaje', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'DRENAJE', TRUE),
('eic', 'sin_electricidad', 'Viviendas sin electricidad', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'ELECTRICIDAD', TRUE),
('eic', 'sin_internet', 'Viviendas sin internet', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'INTERNET', TRUE),
('eic', 'sin_sanitario', 'Viviendas sin taza de baño ni letrina', 'Vivienda', 'Estimación exploratoria municipal EIC 2025.', 'porcentaje', 'Porcentaje de respuestas válidas con la condición indicada.', 'SERSAN', TRUE)
ON CONFLICT (fuente_tipo, clave) DO NOTHING;

-- 3. Permisos para la cuenta de ejecución de la aplicación, si ya existe.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'geosocial_app') THEN
        GRANT USAGE ON SCHEMA public TO geosocial_app;
        GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO geosocial_app;
        GRANT USAGE, SELECT, UPDATE ON ALL SEQUENCES IN SCHEMA public TO geosocial_app;

        -- Permisos para objetos futuros creados por geosocial_admin.
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'geosocial_admin') THEN
            BEGIN
                EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE geosocial_admin IN SCHEMA public GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO geosocial_app';
                EXECUTE 'ALTER DEFAULT PRIVILEGES FOR ROLE geosocial_admin IN SCHEMA public GRANT USAGE, SELECT, UPDATE ON SEQUENCES TO geosocial_app';
            EXCEPTION WHEN insufficient_privilege THEN
                RAISE NOTICE 'No fue posible cambiar privilegios por defecto de geosocial_admin; los permisos de objetos existentes sí fueron aplicados.';
            END;
        END IF;
    END IF;
END $$;

COMMIT;
