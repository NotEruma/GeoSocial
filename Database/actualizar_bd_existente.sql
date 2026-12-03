-- GeoSocial: actualización segura de cartografía para una base ya creada.
-- Ejecutar una sola vez si los objetos aún no existen. Respaldar primero.
BEGIN;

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

DO $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'fk_unidad_cartografia_importacion') THEN
        ALTER TABLE public.unidad_geografica
            ADD CONSTRAINT fk_unidad_cartografia_importacion
            FOREIGN KEY (cartografia_importacion_id)
            REFERENCES public.cartografia_importacion(id) ON DELETE SET NULL;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_unidad_cartografia_importacion
    ON public.unidad_geografica(cartografia_importacion_id);

COMMIT;
