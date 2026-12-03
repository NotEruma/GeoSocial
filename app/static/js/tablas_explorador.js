"use strict";

(() => {
  function montar() {
    const seccion = document.getElementById("view-tablas");
    if (!seccion || document.getElementById("gsTablasExplorador")) return;

    const root = document.createElement("div");
    root.id = "gsTablasExplorador";
    root.className = "gt-explorador";
    seccion.prepend(root);
    seccion.classList.add("gt-explorador-activo");

    const state = {
      catalogo: [], fuente: null, indicador: null, nivel: null,
      vista: "cuadricula", busqueda: "", resultados: [],
      pagina: 0, porPagina: 50, totalApi: null,
      cargando: false, error: "", aviso: ""
    };
    let controlador = null;
    const nombreFuente = f => f === "censo" ? "Censo de Población y Vivienda" :
      f === "eic" ? "Encuesta Intercensal" : f.toUpperCase();
    const nivelesOrdenados = ["ageb", "manzana", "localidad", "municipio", "entidad", "colonia"];
    const nombreNivel = n => ({ageb:"AGEB",manzana:"Manzana",localidad:"Localidad",municipio:"Municipio",entidad:"Entidad",colonia:"Colonia"})[n] || n;
    const nodo = (tag, clase, texto) => {
      const el = document.createElement(tag);
      if (clase) el.className = clase;
      if (texto !== undefined && texto !== null) el.textContent = String(texto);
      return el;
    };
    const boton = (texto, accion, clase = "") => {
      const b = nodo("button", `gt-btn ${clase}`.trim(), texto);
      b.type = "button";
      b.addEventListener("click", accion);
      return b;
    };
    const texto = v => v === null || v === undefined || v === "" ? "No disponible" : String(v);
    const formatear = v => typeof v === "number" ? v.toLocaleString("es-MX", { maximumFractionDigits: 4 }) : texto(v);
    const fuentes = () => {
      const mapa = new Map();
      for (const item of state.catalogo) {
        if (!item.fuente || !item.anio) continue;
        const llave = `${item.fuente}:${item.anio}`;
        if (!mapa.has(llave)) mapa.set(llave, { clave: llave, fuente: item.fuente, anio: item.anio, total: 0 });
        mapa.get(llave).total++;
      }
      return [...mapa.values()].sort((a,b) => b.anio-a.anio);
    };
    const indicadores = () => state.catalogo.filter(i =>
      `${i.fuente}:${i.anio}` === state.fuente?.clave &&
      `${i.nombre || i.clave} ${i.grupo || ""} ${i.clave}`.toLocaleLowerCase("es").includes(state.busqueda.toLocaleLowerCase("es"))
    ).sort((a,b) => String(a.nombre || a.clave).localeCompare(String(b.nombre || b.clave),"es"));

    function cabecera(titulo, subtitulo) {
      const head = nodo("div", "gt-head");
      const copy = nodo("div");
      copy.append(nodo("p","gt-eyebrow",""), nodo("h2", "", titulo), nodo("p","gt-muted",subtitulo));
      head.append(copy);
      root.append(head);
    }

    function barraVista() {
      const zona = nodo("div", "gt-vistas");
      for (const [modo, icono, nombre] of [["cuadricula", "▦", "Cuadrícula"],["lista", "☷", "Lista"]]) {
        const b = boton(`${icono} ${nombre}`, () => { state.vista = modo; render(); }, state.vista === modo ? "gt-activo" : "");
        b.setAttribute("aria-pressed", String(state.vista === modo));
        zona.append(b);
      }
      return zona;
    }

    function renderFuentes() {
      cabecera("Tablas de datos", "Selecciona un conjunto estadístico para explorar sus indicadores y registros.");
      const barra = nodo("div", "gt-toolbar");
      barra.append(nodo("p", "gt-muted", `${fuentes().length} fuentes y periodos disponibles`), barraVista());
      root.append(barra);
      const listado = nodo("div", `gt-items ${state.vista === "lista" ? "gt-lista" : "gt-grid-fuentes"}`);
      for (const fuente of fuentes()) {
        const tarjeta = boton("", () => { state.fuente = fuente; state.indicador = null; state.busqueda = ""; render(); }, "gt-card gt-fuente");
        tarjeta.append(nodo("span", "gt-card-icon", fuente.fuente === "censo" ? "▦" : "◫"));
        const info = nodo("div", "gt-card-info");
        info.append(nodo("strong", "", nombreFuente(fuente.fuente)), nodo("p", "gt-muted", `INEGI · ${fuente.anio}`), nodo("span", "gt-pill", `${fuente.total} indicadores`));
        tarjeta.append(info, nodo("span", "gt-chevron", "›"));
        listado.append(tarjeta);
      }
      if (!fuentes().length) listado.append(nodo("p", "gt-muted", "El catálogo aún no tiene fuentes disponibles."));
      root.append(listado);
    }

    function renderIndicadores() {
      root.append(boton("← Volver a fuentes", () => { state.fuente = null; state.indicador = null; render(); }, "gt-volver"));
      cabecera(`${nombreFuente(state.fuente.fuente)} ${state.fuente.anio}`, "Elige un indicador para consultar sus valores por territorio.");
      const barra = nodo("div", "gt-toolbar");
      const buscar = nodo("input", "gt-buscar");
      buscar.type = "search";
      buscar.placeholder = "Buscar indicador o categoría…";
      buscar.setAttribute("aria-label", "Buscar indicador");
      buscar.value = state.busqueda;
      buscar.addEventListener("input", () => { state.busqueda = buscar.value; actualizarListado(); });
      barra.append(buscar, barraVista());
      root.append(barra);
      const contador = nodo("p", "gt-muted gt-contador");
      contador.id = "gtContador";
      root.append(contador);
      const listado = nodo("div");
      listado.id = "gtListadoIndicadores";
      root.append(listado);
      function actualizarListado() {
        const items = indicadores();
        contador.textContent = `${items.length} indicadores`;
        listado.className = `gt-items ${state.vista === "lista" ? "gt-lista" : "gt-grid-indicadores"}`;
        listado.replaceChildren();
        for (const item of items) {
          const tarjeta = boton("", () => { state.indicador = item; state.nivel = elegirNivel(item); state.pagina = 0; void cargarValores(); }, "gt-card gt-indicador");
          tarjeta.append(nodo("span", "gt-grupo", item.grupo || "Indicador"), nodo("strong", "", item.nombre || item.clave));
          tarjeta.append(nodo("span", "gt-detalle", (item.niveles || []).map(nombreNivel).join(" · ") || "Nivel sin especificar"));
          listado.append(tarjeta);
        }
        if (!items.length) listado.append(nodo("p", "gt-muted", "No hay indicadores que coincidan con la búsqueda."));
      }
      actualizarListado();
    }

    function elegirNivel(item) {
      const disponibles = Array.isArray(item.niveles) ? item.niveles : [];
      return nivelesOrdenados.find(n => disponibles.includes(n)) || disponibles[0] || "municipio";
    }

    async function descargarResultados(formato, botonDescarga) {
      if (!state.indicador || !state.fuente) return;

      const item = state.indicador;

      const params = new URLSearchParams({
        fuente: item.fuente,
        anio: String(item.anio),
        indicador: item.clave,
        nivel: state.nivel,
        formato
      });

      const jwt = window.GeoSocialSesion?.token?.();

      if (!jwt) {
        alert("Debes iniciar sesión para exportar resultados.");
        return;
      }

      const textoOriginal = botonDescarga.textContent;
      botonDescarga.disabled = true;
      botonDescarga.textContent = "Preparando archivo…";

      try {
        const respuesta = await fetch(
          `/api/indicadores/exportar?${params}`,
          {
            headers: {
              Authorization: `Bearer ${jwt}`
            },
            cache: "no-store"
          }
        );

        if (!respuesta.ok) {
          const error = await respuesta.json().catch(() => ({}));
          throw new Error(
            typeof error.detail === "string"
              ? error.detail
              : `Error HTTP ${respuesta.status}`
          );
        }

        const archivo = await respuesta.blob();
        const url = URL.createObjectURL(archivo);

        const nombreSeguro = item.clave.replace(
          /[^a-zA-Z0-9_-]/g,
          "_"
        );

        const nombreArchivo =
          `GeoSocial_${item.fuente}_${item.anio}_` +
          `${nombreSeguro}_${state.nivel}.${formato}`;

        const enlace = document.createElement("a");
        enlace.href = url;
        enlace.download = nombreArchivo;
        document.body.append(enlace);
        enlace.click();
        enlace.remove();

        setTimeout(() => URL.revokeObjectURL(url), 1000);

      } catch (error) {
        alert(`No se pudo exportar: ${error.message}`);
      } finally {
        botonDescarga.disabled = false;
        botonDescarga.textContent = textoOriginal;
      }
    }

    function renderDetalle() {
      root.append(boton("← Volver a indicadores", () => { controlador?.abort(); state.indicador = null; state.error = ""; state.aviso = ""; render(); }, "gt-volver"));
      cabecera(state.indicador.nombre || state.indicador.clave, `${nombreFuente(state.fuente.fuente)} ${state.fuente.anio} · ${state.indicador.grupo || "Indicador"}`);
      const barra = nodo("div", "gt-toolbar");
      const niveles = Array.isArray(state.indicador.niveles) ? state.indicador.niveles : [];
      const selector = nodo("select", "gt-nivel");
      selector.setAttribute("aria-label","Nivel geográfico");
      for (const nivel of niveles.length ? niveles : [state.nivel]) {
        const op = nodo("option", "", nombreNivel(nivel)); op.value = nivel; selector.append(op);
      }
      selector.value = state.nivel;
      selector.addEventListener("change", () => {state.nivel = selector.value; state.pagina = 0; void cargarValores();});
      barra.append(selector, boton("Actualizar", () => void cargarValores(), "gt-refrescar"));
      root.append(barra);
      if (state.cargando) { root.append(nodo("p", "gt-muted", "Cargando valores…")); return; }
      if (state.error) { root.append(nodo("p", "gt-error", state.error)); return; }
      if (state.aviso) root.append(nodo("p", "gt-aviso", state.aviso));
      root.append(nodo("p", "gt-muted", `${state.resultados.length} registros recibidos${state.totalApi !== null && state.totalApi !== state.resultados.length ? ` · total reportado por API: ${state.totalApi}` : ""}`));

      const exportacion = nodo("div", "gt-exportacion");

      const informacionExportacion = nodo(
        "div",
        "gt-exportacion-info"
      );

      informacionExportacion.append(
        nodo("strong", "", "Exportar resultados"),
        nodo(
          "p",
          "gt-muted",
          "Descarga todos los registros del indicador y " +
          "nivel geográfico seleccionados."
        )
      );

      const accionesExportacion = nodo(
        "div",
        "gt-exportacion-acciones"
      );

      const botonCsv = boton(
        "↓ Exportar CSV",
        () => descargarResultados("csv", botonCsv),
        "gt-exportar-csv"
      );

      const botonExcel = boton(
        "↓ Exportar Excel",
        () => descargarResultados("xlsx", botonExcel),
        "gt-exportar-excel"
      );

      botonCsv.disabled = state.resultados.length === 0;
      botonExcel.disabled = state.resultados.length === 0;

      accionesExportacion.append(botonCsv, botonExcel);
      exportacion.append(
        informacionExportacion,
        accionesExportacion
      );

      root.append(exportacion);

      const contenedor = nodo("div", "gt-tabla-scroll");
      const tabla = nodo("table", "gt-tabla");
      const thead = nodo("thead"); const thr = nodo("tr");
      for (const c of ["CVEGEO", "Valor", "Estado"]) thr.append(nodo("th", "", c));
      thead.append(thr); tabla.append(thead);
      const tbody = nodo("tbody");
      const comienzo = state.pagina * state.porPagina;
      for (const item of state.resultados.slice(comienzo, comienzo + state.porPagina)) {
        const tr = nodo("tr");
        const estadoVisible =
          state.fuente.fuente === "eic" &&
          item.estado === "preliminar"
            ? "Procesado · Referencia municipal"
            : texto(item.estado);

        tr.append(
          nodo("td", "", texto(item.cvegeo)),
          nodo("td", "gt-num", formatear(item.valor)),
          nodo("td", "", estadoVisible)
        );
        tbody.append(tr);
      }
      tabla.append(tbody); contenedor.append(tabla); root.append(contenedor);
      if (!state.resultados.length) root.append(nodo("p", "gt-muted", "No se recibieron resultados para esta combinación."));
      if (state.resultados.length > state.porPagina) {
        const paginas = Math.ceil(state.resultados.length/state.porPagina);
        const pie = nodo("div", "gt-paginacion");
        const anterior = boton("Anterior", () => {state.pagina--; render();}); anterior.disabled = state.pagina === 0;
        const siguiente = boton("Siguiente", () => {state.pagina++; render();}); siguiente.disabled = state.pagina >= paginas-1;
        pie.append(anterior,nodo("span", "", `Página ${state.pagina+1} de ${paginas}`),siguiente);
        root.append(pie);
      }
      if (state.fuente.fuente === "eic") {
        root.append(
          nodo(
            "p",
            "gt-nota",
            "Referencia municipal complementaria obtenida de los microdatos " +
            "de la Encuesta Intercensal 2025. Los indicadores fueron calculados " +
            "por GeoSocial y no cuentan con medidas de precisión muestral. " +
            "No se utilizan para el análisis de vulnerabilidad por AGEB o manzana."
          )
        );
      }
    }

    function render() {
      root.replaceChildren();
      if (state.indicador) renderDetalle();
      else if (state.fuente) renderIndicadores();
      else renderFuentes();
    }

    async function jsonSeguro(response) {
      let body = null; try {body = await response.json();} catch {}
      if (!response.ok) throw new Error(typeof body?.detail === "string" ? body.detail : `Error HTTP ${response.status}`);
      return body;
    }

    async function cargarCatalogo() {
      root.replaceChildren(nodo("p", "gt-muted", "Consultando fuentes disponibles…"));
      try {
        const r = await fetch("/api/catalogo/indicadores", {cache:"no-store"});
        const data = await jsonSeguro(r);
        state.catalogo = Array.isArray(data.indicadores) ? data.indicadores : [];
        render();
      } catch (e) { root.replaceChildren(nodo("p", "gt-error", `No fue posible cargar el catálogo: ${e.message}`)); }
    }

    async function cargarValores() {
      controlador?.abort();
      const actual = new AbortController(); controlador = actual;
      const item = state.indicador;
      const nivel = state.nivel;
      state.cargando = true; state.error = ""; state.aviso = ""; state.resultados = []; render();
      const params = new URLSearchParams({fuente:item.fuente, anio:String(item.anio), indicador:item.clave, nivel});
      const token = window.GeoSocialSesion?.token?.();
      const headers = token ? {Authorization:`Bearer ${token}`} : {};
      try {
        const resp = await fetch(`/api/indicadores/valores?${params}`, {headers, signal:actual.signal, cache:"no-store"});
        const datos = await jsonSeguro(resp);
        if (controlador !== actual) return;
        state.resultados = Array.isArray(datos.resultados) ? datos.resultados : [];
        state.totalApi = Number.isFinite(datos.total) ? datos.total : null;
        state.aviso = datos.aviso || "";
        state.pagina = 0;
      } catch (e) {
        if (e.name === "AbortError" || controlador !== actual) return;
        state.error = e.message + (String(e.message).includes("permiso") || String(e.message).includes("401") || String(e.message).includes("403") ? ". Inicia sesión con una cuenta autorizada." : "");
      } finally {
        if (controlador === actual) { state.cargando = false; render(); }
      }
    }
    document.addEventListener("geosocial:sesion", () => {
      if (state.indicador && state.error) void cargarValores();
    });

    document.addEventListener(
      "geosocial:datos-actualizados",
      async () => {
        controlador?.abort();
        state.indicador = null;
        state.fuente = null;
        state.nivel = null;
        state.resultados = [];
        state.pagina = 0;
        await cargarCatalogo();
      }
    );

    void cargarCatalogo();
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", montar, {once:true});
  else montar();
})();
