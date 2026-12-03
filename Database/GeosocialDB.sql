--
-- PostgreSQL database dump
--

-- Dumped from database version 17.5 (Debian 17.5-1.pgdg110+1)
-- Dumped by pg_dump version 17.5 (Debian 17.5-1.pgdg110+1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: tiger; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA IF NOT EXISTS tiger;


--
-- Name: tiger_data; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA IF NOT EXISTS tiger_data;


--
-- Name: topology; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA IF NOT EXISTS topology;


--
-- Name: SCHEMA topology; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA topology IS 'PostGIS Topology schema';


--
-- Name: fuzzystrmatch; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS fuzzystrmatch WITH SCHEMA public;


--
-- Name: EXTENSION fuzzystrmatch; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION fuzzystrmatch IS 'determine similarities and distance between strings';


--
-- Name: postgis; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA public;


--
-- Name: EXTENSION postgis; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION postgis IS 'PostGIS geometry and geography spatial types and functions';


--
-- Name: postgis_tiger_geocoder; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS postgis_tiger_geocoder WITH SCHEMA tiger;


--
-- Name: EXTENSION postgis_tiger_geocoder; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION postgis_tiger_geocoder IS 'PostGIS tiger geocoder and reverse geocoder';


--
-- Name: postgis_topology; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS postgis_topology WITH SCHEMA topology;


--
-- Name: EXTENSION postgis_topology; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION postgis_topology IS 'PostGIS topology spatial types and functions';


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: conjunto_datos; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.conjunto_datos (
    id bigint NOT NULL,
    fuente_id bigint NOT NULL,
    nombre text NOT NULL,
    anio_referencia smallint NOT NULL,
    fecha_publicacion date,
    fecha_descarga date,
    url_origen text,
    nombre_archivo text,
    sha256_archivo character(64),
    version text
);


--
-- Name: conjunto_datos_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.conjunto_datos ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.conjunto_datos_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: datos_censales; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.datos_censales (
    id bigint NOT NULL,
    unidad_geografica_id bigint NOT NULL,
    conjunto_datos_id bigint NOT NULL,
    pobtot numeric(14,3),
    pobfem numeric(14,3),
    pobmas numeric(14,3),
    p_60ymas numeric(14,3),
    p_60ymas_f numeric(14,3),
    p_60ymas_m numeric(14,3),
    pob65_mas numeric(14,3),
    psinder numeric(14,3),
    p_15ymas numeric(14,3),
    p15ym_an numeric(14,3),
    p15ym_se numeric(14,3),
    p15pri_in numeric(14,3),
    graproes numeric(14,3),
    pcon_disc numeric(14,3),
    vivparh_cv numeric(14,3),
    vph_pisoti numeric(14,3),
    vph_s_elec numeric(14,3),
    vph_aguafv numeric(14,3),
    vph_nodren numeric(14,3),
    vph_ndeaed numeric(14,3),
    p3a5_noa numeric(14,3),
    p6a11_noa numeric(14,3),
    p12a14noa numeric(14,3),
    p15sec_in numeric(14,3),
    pder_ss numeric(14,3),
    pcon_limi numeric(14,3),
    vph_1cuart numeric(14,3),
    pro_ocup_c numeric(14,3),
    vph_sincint numeric(14,3),
    vph_inter numeric(14,3),
    estados_especiales jsonb DEFAULT '{}'::jsonb NOT NULL
);


--
-- Name: datos_censales_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.datos_censales ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.datos_censales_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: entidad_federativa; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.entidad_federativa (
    id bigint NOT NULL,
    cve_ent character(2) NOT NULL,
    nombre text NOT NULL
);


--
-- Name: entidad_federativa_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.entidad_federativa ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.entidad_federativa_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: fuente; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.fuente (
    id bigint NOT NULL,
    siglas text NOT NULL,
    nombre text NOT NULL,
    url_oficial text
);

--
-- Name: fuente_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.fuente ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.fuente_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);

INSERT INTO public.fuente (siglas, nombre, url_oficial)
SELECT 'INEGI', 'Instituto Nacional de Estadística y Geografía',
       'https://www.inegi.org.mx/'
WHERE NOT EXISTS (
    SELECT 1 FROM public.fuente WHERE siglas = 'INEGI'
);



--
-- Name: importacion; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.importacion (
    id bigint NOT NULL,
    conjunto_datos_id bigint NOT NULL,
    usuario_id bigint,
    inicio timestamp with time zone DEFAULT now() NOT NULL,
    fin timestamp with time zone,
    estado text NOT NULL,
    filas_leidas integer DEFAULT 0,
    filas_importadas integer DEFAULT 0,
    detalle text,
    CONSTRAINT importacion_estado_check CHECK ((estado = ANY (ARRAY['iniciada'::text, 'completada'::text, 'fallida'::text])))
);


--
-- Name: importacion_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.importacion ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.importacion_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: indicador_definicion; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.indicador_definicion (
    id bigint NOT NULL,
    fuente_tipo character varying(30) NOT NULL,
    clave character varying(100) NOT NULL,
    nombre text NOT NULL,
    grupo character varying(100) NOT NULL,
    descripcion text,
    unidad character varying(30) DEFAULT 'personas'::character varying NOT NULL,
    metodo_calculo text,
    columna_origen character varying(100),
    activo boolean DEFAULT true NOT NULL,
    creado_en timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT chk_indicador_unidad CHECK (((unidad)::text = ANY ((ARRAY['personas'::character varying, 'viviendas'::character varying, 'porcentaje'::character varying, 'promedio'::character varying, 'indice'::character varying, 'otro'::character varying])::text[])))
);


--
-- Name: indicador_definicion_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.indicador_definicion ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.indicador_definicion_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: indicador_disponibilidad; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.indicador_disponibilidad (
    id bigint NOT NULL,
    indicador_id bigint NOT NULL,
    conjunto_datos_id bigint NOT NULL,
    nivel_geografico character varying(30) NOT NULL,
    representacion character varying(30) NOT NULL,
    estado character varying(30) DEFAULT 'importado'::character varying NOT NULL,
    notas text,
    CONSTRAINT chk_nivel_disponibilidad CHECK (((nivel_geografico)::text = ANY ((ARRAY['entidad'::character varying, 'municipio'::character varying, 'localidad'::character varying, 'ageb'::character varying, 'manzana'::character varying, 'colonia'::character varying])::text[]))),
    CONSTRAINT chk_representacion_disponibilidad CHECK (((representacion)::text = ANY ((ARRAY['poligonos'::character varying, 'resumen'::character varying])::text[])))
);


--
-- Name: indicador_disponibilidad_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.indicador_disponibilidad ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.indicador_disponibilidad_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: indicadores_encuesta; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.indicadores_encuesta (
    id bigint NOT NULL,
    fuente character varying(100) NOT NULL,
    anio integer NOT NULL,
    cvegeo character varying(10) NOT NULL,
    clave_indicador character varying(100) NOT NULL,
    nombre_indicador text NOT NULL,
    grupo character varying(100) NOT NULL,
    archivo_origen character varying(30) NOT NULL,
    variable_origen character varying(100) NOT NULL,
    numerador_expandido numeric,
    denominador_expandido numeric,
    registros_validos integer,
    porcentaje numeric(12,6),
    error_estandar numeric,
    coeficiente_variacion numeric,
    intervalo_inferior numeric,
    intervalo_superior numeric,
    estado character varying(30) DEFAULT 'preliminar'::character varying NOT NULL,
    nota text,
    fecha_importacion timestamp with time zone DEFAULT CURRENT_TIMESTAMP,
    indicador_id bigint,
    conjunto_datos_id bigint,
    CONSTRAINT chk_estado_encuesta CHECK (((estado)::text = ANY ((ARRAY['preliminar'::character varying, 'validado'::character varying, 'no_publicable'::character varying])::text[])))
);


--
-- Name: indicadores_encuesta_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.indicadores_encuesta_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: indicadores_encuesta_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.indicadores_encuesta_id_seq OWNED BY public.indicadores_encuesta.id;


--
-- Name: localidad; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.localidad (
    id bigint NOT NULL,
    municipio_id bigint NOT NULL,
    cve_loc character(4) NOT NULL,
    nombre text NOT NULL
);


--
-- Name: localidad_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.localidad ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.localidad_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: municipio; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.municipio (
    id bigint NOT NULL,
    entidad_id bigint NOT NULL,
    cve_mun character(3) NOT NULL,
    nombre text NOT NULL
);


--
-- Name: municipio_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.municipio ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.municipio_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: resultado_indicador; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.resultado_indicador (
    id bigint NOT NULL,
    disponibilidad_id bigint NOT NULL,
    territorio_id bigint NOT NULL,
    valor numeric,
    numerador numeric,
    denominador numeric,
    error_estandar numeric,
    coeficiente_variacion numeric,
    intervalo_inferior numeric,
    intervalo_superior numeric,
    estado character varying(30) DEFAULT 'preliminar'::character varying NOT NULL,
    nota text,
    actualizado_en timestamp with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT chk_estado_resultado CHECK (((estado)::text = ANY ((ARRAY['preliminar'::character varying, 'validado'::character varying, 'no_publicable'::character varying, 'importado'::character varying])::text[])))
);


--
-- Name: resultado_indicador_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.resultado_indicador ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.resultado_indicador_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: territorio_estadistico; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.territorio_estadistico (
    id bigint NOT NULL,
    nivel_geografico character varying(30) NOT NULL,
    cvegeo character varying(32) NOT NULL,
    nombre text,
    municipio_id bigint,
    unidad_geografica_id bigint,
    CONSTRAINT chk_nivel_territorio CHECK (((nivel_geografico)::text = ANY ((ARRAY['entidad'::character varying, 'municipio'::character varying, 'localidad'::character varying, 'ageb'::character varying, 'manzana'::character varying, 'colonia'::character varying])::text[])))
);


--
-- Name: territorio_estadistico_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.territorio_estadistico ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.territorio_estadistico_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: unidad_geografica; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.unidad_geografica (
    id bigint NOT NULL,
    localidad_id bigint NOT NULL,
    unidad_padre_id bigint,
    tipo text NOT NULL,
    cvegeo character varying(32) NOT NULL,
    cve_ageb character(4),
    cve_mza character(3),
    anio_marco smallint NOT NULL,
    geom public.geometry(MultiPolygon,4326),
    CONSTRAINT unidad_geografica_check CHECK ((((tipo = 'localidad'::text) AND (cve_ageb IS NULL) AND (cve_mza IS NULL)) OR ((tipo = 'ageb'::text) AND (cve_ageb IS NOT NULL) AND (cve_mza IS NULL)) OR ((tipo = 'manzana'::text) AND (cve_ageb IS NOT NULL) AND (cve_mza IS NOT NULL)) OR (tipo = 'colonia'::text))),
    CONSTRAINT unidad_geografica_tipo_check CHECK ((tipo = ANY (ARRAY['localidad'::text, 'ageb'::text, 'manzana'::text, 'colonia'::text])))
);


--
-- Name: unidad_geografica_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.unidad_geografica ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.unidad_geografica_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: usuario; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.usuario (
    id bigint NOT NULL,
    nombre text NOT NULL,
    email text,
    password_hash text NOT NULL,
    rol text NOT NULL,
    activo boolean DEFAULT true NOT NULL,
    creado_en timestamp with time zone DEFAULT now() NOT NULL,
    debe_cambiar_password boolean DEFAULT false NOT NULL,
    CONSTRAINT usuario_rol_check CHECK ((rol = ANY (ARRAY['administrador'::text, 'usuario'::text])))
);


--
-- Name: usuario_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.usuario ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.usuario_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: indicadores_encuesta id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicadores_encuesta ALTER COLUMN id SET DEFAULT nextval('public.indicadores_encuesta_id_seq'::regclass);


--
-- Name: conjunto_datos conjunto_datos_fuente_id_nombre_anio_referencia_version_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conjunto_datos
    ADD CONSTRAINT conjunto_datos_fuente_id_nombre_anio_referencia_version_key UNIQUE (fuente_id, nombre, anio_referencia, version);


--
-- Name: conjunto_datos conjunto_datos_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conjunto_datos
    ADD CONSTRAINT conjunto_datos_pkey PRIMARY KEY (id);


--
-- Name: datos_censales datos_censales_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.datos_censales
    ADD CONSTRAINT datos_censales_pkey PRIMARY KEY (id);


--
-- Name: datos_censales datos_censales_unidad_geografica_id_conjunto_datos_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.datos_censales
    ADD CONSTRAINT datos_censales_unidad_geografica_id_conjunto_datos_id_key UNIQUE (unidad_geografica_id, conjunto_datos_id);


--
-- Name: entidad_federativa entidad_federativa_cve_ent_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.entidad_federativa
    ADD CONSTRAINT entidad_federativa_cve_ent_key UNIQUE (cve_ent);


--
-- Name: entidad_federativa entidad_federativa_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.entidad_federativa
    ADD CONSTRAINT entidad_federativa_pkey PRIMARY KEY (id);


--
-- Name: fuente fuente_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fuente
    ADD CONSTRAINT fuente_pkey PRIMARY KEY (id);


--
-- Name: fuente fuente_siglas_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.fuente
    ADD CONSTRAINT fuente_siglas_key UNIQUE (siglas);


--
-- Name: importacion importacion_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.importacion
    ADD CONSTRAINT importacion_pkey PRIMARY KEY (id);


--
-- Name: indicador_definicion indicador_definicion_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_definicion
    ADD CONSTRAINT indicador_definicion_pkey PRIMARY KEY (id);


--
-- Name: indicador_disponibilidad indicador_disponibilidad_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_disponibilidad
    ADD CONSTRAINT indicador_disponibilidad_pkey PRIMARY KEY (id);


--
-- Name: indicadores_encuesta indicadores_encuesta_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicadores_encuesta
    ADD CONSTRAINT indicadores_encuesta_pkey PRIMARY KEY (id);


--
-- Name: localidad localidad_municipio_id_cve_loc_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.localidad
    ADD CONSTRAINT localidad_municipio_id_cve_loc_key UNIQUE (municipio_id, cve_loc);


--
-- Name: localidad localidad_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.localidad
    ADD CONSTRAINT localidad_pkey PRIMARY KEY (id);


--
-- Name: municipio municipio_entidad_id_cve_mun_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.municipio
    ADD CONSTRAINT municipio_entidad_id_cve_mun_key UNIQUE (entidad_id, cve_mun);


--
-- Name: municipio municipio_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.municipio
    ADD CONSTRAINT municipio_pkey PRIMARY KEY (id);


--
-- Name: resultado_indicador resultado_indicador_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resultado_indicador
    ADD CONSTRAINT resultado_indicador_pkey PRIMARY KEY (id);


--
-- Name: territorio_estadistico territorio_estadistico_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.territorio_estadistico
    ADD CONSTRAINT territorio_estadistico_pkey PRIMARY KEY (id);


--
-- Name: unidad_geografica unidad_geografica_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unidad_geografica
    ADD CONSTRAINT unidad_geografica_pkey PRIMARY KEY (id);


--
-- Name: unidad_geografica unidad_geografica_tipo_cvegeo_anio_marco_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unidad_geografica
    ADD CONSTRAINT unidad_geografica_tipo_cvegeo_anio_marco_key UNIQUE (tipo, cvegeo, anio_marco);


--
-- Name: indicador_definicion uq_indicador_clave; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_definicion
    ADD CONSTRAINT uq_indicador_clave UNIQUE (fuente_tipo, clave);


--
-- Name: indicador_disponibilidad uq_indicador_disponibilidad; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_disponibilidad
    ADD CONSTRAINT uq_indicador_disponibilidad UNIQUE (indicador_id, conjunto_datos_id, nivel_geografico);


--
-- Name: indicadores_encuesta uq_indicador_encuesta; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicadores_encuesta
    ADD CONSTRAINT uq_indicador_encuesta UNIQUE (fuente, anio, cvegeo, clave_indicador);


--
-- Name: resultado_indicador uq_resultado_territorio; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resultado_indicador
    ADD CONSTRAINT uq_resultado_territorio UNIQUE (disponibilidad_id, territorio_id);


--
-- Name: territorio_estadistico uq_territorio_estadistico; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.territorio_estadistico
    ADD CONSTRAINT uq_territorio_estadistico UNIQUE (nivel_geografico, cvegeo);


--
-- Name: usuario usuario_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario
    ADD CONSTRAINT usuario_email_key UNIQUE (email);


--
-- Name: usuario usuario_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.usuario
    ADD CONSTRAINT usuario_pkey PRIMARY KEY (id);


--
-- Name: idx_datos_censales_conjunto; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_datos_censales_conjunto ON public.datos_censales USING btree (conjunto_datos_id);


--
-- Name: idx_datos_censales_unidad; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_datos_censales_unidad ON public.datos_censales USING btree (unidad_geografica_id);


--
-- Name: idx_disponibilidad_conjunto; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_disponibilidad_conjunto ON public.indicador_disponibilidad USING btree (conjunto_datos_id, nivel_geografico);


--
-- Name: idx_unidad_geom; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_unidad_geom ON public.unidad_geografica USING gist (geom);


--
-- Name: idx_unidad_localidad_tipo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_unidad_localidad_tipo ON public.unidad_geografica USING btree (localidad_id, tipo);


--
-- Name: idx_unidad_padre; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_unidad_padre ON public.unidad_geografica USING btree (unidad_padre_id);


--
-- Name: uq_usuario_email_normalizado; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_usuario_email_normalizado ON public.usuario USING btree (lower(email));


--
-- Name: uq_usuario_nombre_normalizado; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX uq_usuario_nombre_normalizado ON public.usuario USING btree (lower(btrim(nombre)));


--
-- Name: ux_usuario_email_normalizado; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX ux_usuario_email_normalizado ON public.usuario USING btree (lower(btrim(email)));


--
-- Name: conjunto_datos conjunto_datos_fuente_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.conjunto_datos
    ADD CONSTRAINT conjunto_datos_fuente_id_fkey FOREIGN KEY (fuente_id) REFERENCES public.fuente(id);


--
-- Name: datos_censales datos_censales_conjunto_datos_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.datos_censales
    ADD CONSTRAINT datos_censales_conjunto_datos_id_fkey FOREIGN KEY (conjunto_datos_id) REFERENCES public.conjunto_datos(id);


--
-- Name: datos_censales datos_censales_unidad_geografica_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.datos_censales
    ADD CONSTRAINT datos_censales_unidad_geografica_id_fkey FOREIGN KEY (unidad_geografica_id) REFERENCES public.unidad_geografica(id);


--
-- Name: importacion importacion_conjunto_datos_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.importacion
    ADD CONSTRAINT importacion_conjunto_datos_id_fkey FOREIGN KEY (conjunto_datos_id) REFERENCES public.conjunto_datos(id);


--
-- Name: importacion importacion_usuario_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.importacion
    ADD CONSTRAINT importacion_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES public.usuario(id);


--
-- Name: indicador_disponibilidad indicador_disponibilidad_conjunto_datos_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_disponibilidad
    ADD CONSTRAINT indicador_disponibilidad_conjunto_datos_id_fkey FOREIGN KEY (conjunto_datos_id) REFERENCES public.conjunto_datos(id);


--
-- Name: indicador_disponibilidad indicador_disponibilidad_indicador_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicador_disponibilidad
    ADD CONSTRAINT indicador_disponibilidad_indicador_id_fkey FOREIGN KEY (indicador_id) REFERENCES public.indicador_definicion(id);


--
-- Name: indicadores_encuesta indicadores_encuesta_conjunto_datos_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicadores_encuesta
    ADD CONSTRAINT indicadores_encuesta_conjunto_datos_id_fkey FOREIGN KEY (conjunto_datos_id) REFERENCES public.conjunto_datos(id);


--
-- Name: indicadores_encuesta indicadores_encuesta_indicador_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.indicadores_encuesta
    ADD CONSTRAINT indicadores_encuesta_indicador_id_fkey FOREIGN KEY (indicador_id) REFERENCES public.indicador_definicion(id);


--
-- Name: localidad localidad_municipio_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.localidad
    ADD CONSTRAINT localidad_municipio_id_fkey FOREIGN KEY (municipio_id) REFERENCES public.municipio(id);


--
-- Name: municipio municipio_entidad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.municipio
    ADD CONSTRAINT municipio_entidad_id_fkey FOREIGN KEY (entidad_id) REFERENCES public.entidad_federativa(id);


--
-- Name: resultado_indicador resultado_indicador_disponibilidad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resultado_indicador
    ADD CONSTRAINT resultado_indicador_disponibilidad_id_fkey FOREIGN KEY (disponibilidad_id) REFERENCES public.indicador_disponibilidad(id);


--
-- Name: resultado_indicador resultado_indicador_territorio_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.resultado_indicador
    ADD CONSTRAINT resultado_indicador_territorio_id_fkey FOREIGN KEY (territorio_id) REFERENCES public.territorio_estadistico(id);


--
-- Name: territorio_estadistico territorio_estadistico_municipio_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.territorio_estadistico
    ADD CONSTRAINT territorio_estadistico_municipio_id_fkey FOREIGN KEY (municipio_id) REFERENCES public.municipio(id);


--
-- Name: territorio_estadistico territorio_estadistico_unidad_geografica_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.territorio_estadistico
    ADD CONSTRAINT territorio_estadistico_unidad_geografica_id_fkey FOREIGN KEY (unidad_geografica_id) REFERENCES public.unidad_geografica(id);


--
-- Name: unidad_geografica unidad_geografica_localidad_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unidad_geografica
    ADD CONSTRAINT unidad_geografica_localidad_id_fkey FOREIGN KEY (localidad_id) REFERENCES public.localidad(id);


--
-- Name: unidad_geografica unidad_geografica_unidad_padre_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.unidad_geografica
    ADD CONSTRAINT unidad_geografica_unidad_padre_id_fkey FOREIGN KEY (unidad_padre_id) REFERENCES public.unidad_geografica(id);


--
-- Administración de cartografía: parte integral del esquema GeoSocial.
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


-- Permisos para la cuenta de ejecución de la aplicación, si ya existe.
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

-- PostgreSQL database dump complete
--


