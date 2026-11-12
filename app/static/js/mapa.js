"use strict";

function iniciarGeoSocialMapa() {
  console.log("[GeoSocial Mapa] Iniciando módulo...");

  const mapElement = document.getElementById("geosocialMap");
  const nivelSelect = document.getElementById("mapNivel");
  const indicadorSelect = document.getElementById("mapIndicador");
  const fuenteSelect = document.getElementById("mapFuente");
  const anioSelect = document.getElementById("mapAnio");
  const categoriaSelect = document.getElementById("mapCategoria");
  const buscarInput = document.getElementById("mapBuscar");
  const ficha = document.getElementById("mapFicha");
  const statusElement = document.getElementById("mapStatus");
  
  const requeridos = {
    geosocialMap: mapElement,
    mapNivel: nivelSelect,
    mapIndicador: indicadorSelect,
    mapFuente: fuenteSelect,
    mapAnio: anioSelect,
    mapCategoria: categoriaSelect,
    mapBuscar: buscarInput,
    mapFicha: ficha,
    mapStatus: statusElement
  };

  const faltantes = Object.entries(requeridos)
    .filter(([, elemento]) => !elemento)
    .map(([id]) => id);

  if (faltantes.length) {
    console.error(
      "[GeoSocial Mapa] Faltan elementos HTML:",
      faltantes
    );
    return;
  }

  if (typeof L === "undefined") {
    console.error(
      "[GeoSocial Mapa] Leaflet no está disponible."
    );
    statusElement.textContent =
      "Error: no se pudo cargar la biblioteca del mapa.";
    return;
  }

  const mapa = L.map("geosocialMap").setView([18.145, -94.43], 12);
  L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
    attribution: "&copy; OpenStreetMap contributors", maxZoom: 19
  }).addTo(mapa);

  document.addEventListener("geosocial:mapa-visible", () => mapa.invalidateSize());

  let catalogo = [];
  let capaActual = null;
  let solicitudActual = null;
  let nivelAnterior = null;
  let secuencia = 0;

  function opciones(select, items, preferida) {
    const anterior = preferida ?? select.value;
    select.replaceChildren();
    for (const item of items) {
      const option = document.createElement("option");
      option.value = String(item.valor);
      option.textContent = item.nombre;
      select.append(option);
    }
    if (items.some(x => String(x.valor) === String(anterior))) {
      select.value = String(anterior);
    }
  }

  function limpiarCapa() {
    if (capaActual) {
      mapa.removeLayer(capaActual);
      capaActual = null;
    }
  }

  function indicadorActivo() {
    return catalogo.find(x => x.fuente === fuenteSelect.value &&
      String(x.anio) === anioSelect.value && x.clave === indicadorSelect.value);
  }

  function actualizarAnios() {
    const fuente = fuenteSelect.value;
    const anios = [...new Set(catalogo.filter(x => x.fuente === fuente).map(x => x.anio))]
      .sort((a, b) => b - a);
    opciones(anioSelect, anios.map(anio => ({valor: anio, nombre: String(anio)})));
    actualizarCategorias();
  }

  function actualizarCategorias() {
    const disponibles = catalogo.filter(x => x.fuente === fuenteSelect.value &&
      String(x.anio) === anioSelect.value);
    const grupos = [...new Set(disponibles.map(x => x.grupo))].sort();
    opciones(categoriaSelect, [
      {valor: "todas", nombre: "Todas las categorías"},
      ...grupos.map(grupo => ({valor: grupo, nombre: grupo}))
    ]);
    actualizarIndicadores();
  }

  function actualizarIndicadores() {
    const busqueda = buscarInput.value.trim().toLocaleLowerCase("es-MX");
    const disponibles = catalogo.filter(x => x.fuente === fuenteSelect.value &&
      String(x.anio) === anioSelect.value &&
      (categoriaSelect.value === "todas" || x.grupo === categoriaSelect.value) &&
      x.nombre.toLocaleLowerCase("es-MX").includes(busqueda));
    opciones(indicadorSelect, disponibles.map(x => ({valor: x.clave, nombre: x.nombre})),
      indicadorSelect.value || "pobtot");
    const item = indicadorActivo();
    const esEncuesta = fuenteSelect.value === "eic";
    opciones(nivelSelect, esEncuesta
      ? [{valor: "municipio", nombre: "Municipio (resumen)"}]
      : [{valor: "ageb", nombre: "AGEB urbana"},
         {valor: "manzana", nombre: "Manzana"}]);
    nivelSelect.disabled = esEncuesta;
    if (!item) {
      limpiarCapa();
      ficha.textContent = "No hay indicadores para los filtros elegidos.";
      statusElement.textContent = "Sin indicadores disponibles.";
      return;
    }
    void cargarSeleccion();
  }

  function color(valor, maximo) {
    if (valor === null || valor === undefined) return "#CBD5E1";
    const p = maximo > 0 ? Math.min(valor / maximo, 1) : 0;
    if (p > 0.8) return "#176E6A";
    if (p > 0.6) return "#238B86";
    if (p > 0.4) return "#2FA8A1";
    if (p > 0.2) return "#5FC7C1";
    return "#C8EEEB";
  }

  async function cargarSeleccion() {
    if (solicitudActual) solicitudActual.abort();
    solicitudActual = new AbortController();
    const {signal} = solicitudActual;
    const turno = ++secuencia;
    const item = indicadorActivo();
    if (!item) return;
    ficha.replaceChildren();
    statusElement.textContent = "Consultando indicador...";

    try {
      if (item.representacion === "resumen") {
        limpiarCapa();
        nivelAnterior = null;
        const token = window.GeoSocialSesion?.token?.();
        if (!token) {
          ficha.textContent = "Inicia sesión con permiso de importación para consultar resultados preliminares.";
          statusElement.textContent = "Consulta restringida.";
          return;
        }
        const respuesta = await fetch("/api/encuestas/eic2025/indicadores?cvegeo=30039", {
          signal, cache: "no-store", headers: {Authorization: `Bearer ${token}`}
        });
        if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
        const datos = await respuesta.json();
        if (turno !== secuencia) return;
        const valor = datos.indicadores?.find(x => x.clave_indicador === item.clave);
        const titulo = document.createElement("strong");
        titulo.textContent = item.nombre;
        const cifra = document.createElement("p");
        cifra.textContent = valor?.porcentaje == null ? "Sin dato" :
          `${Number(valor.porcentaje).toLocaleString("es-MX", {maximumFractionDigits: 4})} %`;
        const detalle = document.createElement("p");
        detalle.textContent = `Coatzacoalcos (30039) · ${item.anio} · ${valor?.estado ?? item.estado}`;
        const nota = document.createElement("p");
        nota.textContent = "Estimación municipal preliminar sin precisión muestral validada. No se desagrega por AGEB o manzana.";
        ficha.append(titulo, cifra, detalle, nota);
        statusElement.textContent = "Resumen municipal disponible; sin capa de polígonos para EIC 2025.";
        return;
      }

      const nivel = nivelSelect.value;
      const params = new URLSearchParams({
        nivel, indicador: item.clave, anio: String(item.anio), limit: "10000"
      });
      const respuesta = await fetch(`/api/mapa?${params}`, {signal});
      if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
      const geojson = await respuesta.json();
      if (turno !== secuencia) return;
      const features = geojson.features || [];
      const valores = features.map(f => f.properties?.valor)
        .filter(x => typeof x === "number" && Number.isFinite(x));
      const maximo = valores.length ? Math.max(...valores) : 0;
      const nuevaCapa = L.geoJSON(geojson, {
        style: feature => ({
          color: "#FFFFFF", weight: nivel === "manzana" ? 0.4 : 1,
          opacity: 0.9, fillColor: color(feature.properties?.valor, maximo), fillOpacity: 0.7
        }),
        onEachFeature: (feature, layer) => {
          const props = feature.properties || {};
          const contenedor = document.createElement("div");
          const titulo = document.createElement("strong");
          titulo.textContent = `Clave: ${props.cvegeo ?? "Sin clave"}`;
          const descripcion = document.createElement("p");
          descripcion.textContent = `${item.nombre}: ${props.valor ?? "No disponible"}`;
          contenedor.append(titulo, descripcion);
          layer.bindPopup(contenedor);
        }
      });
      limpiarCapa();
      capaActual = nuevaCapa.addTo(mapa);
      ficha.textContent = `${item.nombre} · Censo ${item.anio} · ${nivel.toUpperCase()}`;
      if (features.length && nivelAnterior !== nivel) {
        mapa.invalidateSize();
        mapa.fitBounds(capaActual.getBounds(), {
          paddingTopLeft: [30, 80], paddingBottomRight: [30, 100], maxZoom: 13
        });
      }
      nivelAnterior = nivel;
      statusElement.textContent = `${features.length} polígonos cargados (${nivel}).`;
    } catch (error) {
      if (error.name === "AbortError" || turno !== secuencia) return;
      console.error(error);
      ficha.textContent = "No se pudo consultar el indicador seleccionado.";
      statusElement.textContent = `Error al cargar indicador: ${error.message}`;
    }
  }

  fuenteSelect.addEventListener("change", actualizarAnios);
  anioSelect.addEventListener("change", actualizarCategorias);
  categoriaSelect.addEventListener("change", actualizarIndicadores);
  buscarInput.addEventListener("input", actualizarIndicadores);
  nivelSelect.addEventListener("change", () => void cargarSeleccion());
  indicadorSelect.addEventListener("change", () => void cargarSeleccion());
  document.addEventListener("geosocial:sesion", () => {
    if (fuenteSelect.value === "eic") void cargarSeleccion();
  });

  async function iniciar() {
    statusElement.textContent = "Cargando catálogo...";
    try {
      const respuesta = await fetch("/api/catalogo/indicadores", {cache: "no-store"});
      if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
      const datos = await respuesta.json();
      catalogo = Array.isArray(datos.indicadores) ? datos.indicadores : [];
      const fuentes = [...new Set(catalogo.map(x => x.fuente))];
      opciones(fuenteSelect, fuentes.map(fuente => ({
        valor: fuente, nombre: fuente === "censo" ? "Censo INEGI" : "Encuesta Intercensal"
      })), fuentes.includes("censo") ? "censo" : fuentes[0]);
      actualizarAnios();
    } catch (error) {
      console.error(error);
      statusElement.textContent = `No se pudo consultar el catálogo: ${error.message}`;
      ficha.textContent = "Revisa que el router del catálogo esté registrado en FastAPI.";
    }
  }

  void iniciar();
}

if (document.readyState === "loading") {
  document.addEventListener(
    "DOMContentLoaded",
    iniciarGeoSocialMapa,
    { once: true }
  );
} else {
  iniciarGeoSocialMapa();
}
