"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const root = document.getElementById("gsDashboard");
  if (!root || document.getElementById("gsDashboardPanorama")) return;

  const panorama = document.createElement("section");
  panorama.id = "gsDashboardPanorama";
  panorama.className = "gs-panorama";

  panorama.innerHTML = `
    <div class="gs-panorama-encabezado">
      <h2>Panorama social de Coatzacoalcos</h2>
      <p>
        Resúmenes obtenidos de las fuentes estadísticas
        disponibles en GeoSocial.
      </p>
    </div>

    <h3>Censo de Población y Vivienda 2020</h3>
    <p class="gs-panorama-nota">
      Distribución de indicadores entre las AGEB urbanas.
      Los valores absolutos no representan por sí solos
      tasas de vulnerabilidad.
    </p>
    <div id="gsResumenCenso" class="gs-panorama-grid"></div>

    <h3>Encuesta Intercensal 2025</h3>
    <p class="gs-panorama-nota">
      Referencia municipal complementaria.
      Los indicadores son derivados de microdatos y
      no cuentan con medidas de precisión muestral
      calculadas por GeoSocial.
    </p>
    <div id="gsResumenEic" class="gs-panorama-grid"></div>
  `;

  root.prepend(panorama);

  const contenedorCenso = panorama.querySelector("#gsResumenCenso");
  const contenedorEic = panorama.querySelector("#gsResumenEic");
  let generacionPanorama = 0;

  function crearElemento(etiqueta, texto, clase = "") {
    const el = document.createElement(etiqueta);
    el.className = clase;
    el.textContent = texto;
    return el;
  }

  // Los botones se capturan aquí porque las tarjetas del carrusel se clonan.
  panorama.addEventListener("click", evento => {
    const boton = evento.target.closest(".gs-cvegeo-enlace");
    if (!boton || !panorama.contains(boton)) return;
    document.dispatchEvent(new CustomEvent("geosocial:ir-zona", {
      detail: {
        cvegeo: boton.dataset.cvegeo,
        nivel: boton.dataset.nivel,
        indicador: boton.dataset.indicador || null
      }
    }));
  });

  function enlaceZona(cvegeo, nivel, indicador = "") {
    const boton = crearElemento("button", String(cvegeo), "gs-cvegeo-enlace");
    boton.type = "button";
    boton.dataset.cvegeo = String(cvegeo);
    boton.dataset.nivel = nivel;
    if (indicador) boton.dataset.indicador = indicador;
    boton.title = `Localizar ${nivel === "ageb" ? "AGEB" : "manzana"} ${cvegeo} en el mapa`;
    boton.setAttribute("aria-label", boton.title);
    return boton;
  }

  function mensaje(contenedor, texto) {
    contenedor.replaceChildren(
      crearElemento("p", texto, "gs-panorama-nota")
    );
  }

  function formato(valor, unidad = "") {
    if (valor === null || !Number.isFinite(Number(valor))) {
      return "Sin dato";
    }

    const numero = Number(valor).toLocaleString("es-MX", {
      maximumFractionDigits: 3
    });

    return unidad === "porcentaje" ? numero + " %" : numero;
  }

  function tarjeta(
    indicador,
    subtitulo,
    valor,
    detalle,
    barras = [],
    maximoEscala = null
  ) {
    const card = document.createElement("article");
    card.className = "gs-panorama-card";

    card.append(
      crearElemento(
        "span",
        subtitulo,
        "gs-panorama-etiqueta"
      ),
      crearElemento(
        "h4",
        indicador.nombre || indicador.clave
      ),
      crearElemento(
        "strong",
        valor,
        "gs-panorama-valor"
      ),
      crearElemento(
        "p",
        detalle,
        "gs-panorama-detalle"
      )
    );

    if (indicador.fuente === "censo" && barras.length) {
      const detalleNodo = card.querySelector(".gs-panorama-detalle");
      detalleNodo.replaceChildren(
        document.createTextNode("Máximo registrado · CVEGEO "),
        enlaceZona(barras[0].etiqueta, "ageb", indicador.clave)
      );
    }

    if (barras.length) {
      const grafica = document.createElement("div");
      grafica.className = "gs-panorama-barras";

      const maximo = maximoEscala ??
        Math.max(...barras.map(b => b.valor), 1);

      for (const item of barras) {
        const fila = document.createElement("div");
        fila.className = "gs-panorama-barra-fila";

        const etiqueta = crearElemento("span", "", "gs-panorama-barra-etiqueta");
        if (indicador.fuente === "censo") {
          etiqueta.append(enlaceZona(item.etiqueta, "ageb", indicador.clave));
        } else {
          etiqueta.textContent = item.etiqueta;
        }

        const pista = document.createElement("div");
        pista.className = "gs-panorama-barra-pista";

        const relleno = document.createElement("div");
        relleno.className = "gs-panorama-barra-relleno";

        const porcentaje = maximo > 0
          ? (item.valor / maximo) * 100
          : 0;

        relleno.style.width =
          `${Math.max(0, Math.min(100, porcentaje))}%`;

        pista.append(relleno);

        const cifra = crearElemento(
          "span",
          item.texto,
          "gs-panorama-barra-valor"
        );

        fila.append(etiqueta, pista, cifra);
        grafica.append(fila);
      }

      card.append(grafica);
    }

    return card;
  }

  async function consultar(item, nivel) {
    const params = new URLSearchParams({
      fuente: item.fuente,
      anio: String(item.anio),
      indicador: item.clave,
      nivel,
      limit: "10000"
    });

    const token = window.GeoSocialSesion?.token?.();
    const headers = token
      ? { Authorization: `Bearer ${token}` }
      : {};

    const respuesta = await fetch(
      `/api/indicadores/valores?${params}`,
      { headers, cache: "no-store" }
    );

    if (!respuesta.ok) {
      throw new Error(`HTTP ${respuesta.status}`);
    }

    return respuesta.json();
  }

  // Mantener el orden inicial elegido, agregando los indicadores restantes.
  function ordenarCatalogo(items, prioritarios) {
    const prioridad = new Map(prioritarios.map((clave, i) => [clave, i]));
    return [...items].sort((a, b) => {
      const ia = prioridad.get(a.clave) ?? 999;
      const ib = prioridad.get(b.clave) ?? 999;
      return ia - ib || a.nombre.localeCompare(b.nombre, "es");
    });
  }

  async function crearTarjetaIndicador(item, nivel) {
    const datos = await consultar(item, nivel);
    const filas = (datos.resultados || []).filter(
      fila => typeof fila.valor === "number" && Number.isFinite(fila.valor)
    );
    if (!filas.length) return null;

    if (nivel === "municipio") {
      const fila = filas[0];
      return tarjeta(
        item,
        "EIC 2025 · Coatzacoalcos",
        formato(fila.valor, item.unidad),
        "Porcentaje municipal · Referencia contextual",
        [{
          etiqueta: "Municipio",
          valor: fila.valor,
          texto: formato(fila.valor, item.unidad)
        }],
        100
      );
    }

    const ordenados = [...filas].sort((a, b) => b.valor - a.valor);
    const mayor = ordenados[0];
    const cincoMayores = ordenados.slice(0, 5).map(fila => ({
      etiqueta: fila.cvegeo,
      valor: fila.valor,
      texto: formato(fila.valor, item.unidad)
    }));

    return tarjeta(
      item,
      `Censo 2020 · ${filas.length} AGEB con dato`,
      formato(mayor.valor, item.unidad),
      `Máximo registrado · CVEGEO ${mayor.cvegeo}`,
      cincoMayores
    );
  }

  function montarCarrusel(contenedor, items, nivel, generacion) {
    // Eliminar controles previos cuando se actualiza la sesión.
    const marcoPrevio = contenedor.closest(".gs-panorama-marco");
    if (marcoPrevio) {
      const navegacionPrevia = marcoPrevio.nextElementSibling;
      if (navegacionPrevia?.classList.contains("gs-panorama-navegacion")) {
        navegacionPrevia.remove();
      }
      marcoPrevio.before(contenedor);
      marcoPrevio.remove();
    }
    contenedor.replaceChildren();

    if (!items.length) {
      mensaje(contenedor, "No hay indicadores disponibles para esta fuente.");
      return;
    }

    const marco = crearElemento("div", "", "gs-panorama-marco");
    marco.dataset.nivel = nivel;
    const ventana = crearElemento("div", "", "gs-panorama-ventana");
    contenedor.before(marco);
    marco.append(ventana);
    ventana.append(contenedor);

    const navegacion = crearElemento("nav", "", "gs-panorama-navegacion");
    navegacion.setAttribute("aria-label", nivel === "ageb"
      ? "Navegación de indicadores del Censo 2020"
      : "Navegación de indicadores EIC 2025");

    const anterior = document.createElement("button");
    anterior.type = "button";
    anterior.textContent = "‹ Anterior";
    anterior.setAttribute("aria-label", "Mostrar indicador anterior");
    const contador = crearElemento("span", "", "gs-panorama-contador");
    contador.setAttribute("aria-live", "polite");
    const siguiente = document.createElement("button");
    siguiente.type = "button";
    siguiente.textContent = "Siguiente ›";
    siguiente.setAttribute("aria-label", "Mostrar indicador siguiente");
    navegacion.append(anterior, contador, siguiente);
    marco.after(navegacion);

    function crearFlecha(lado, simbolo, descripcion) {
      const boton = document.createElement("button");
      boton.type = "button";
      boton.className = `gs-panorama-flecha gs-panorama-flecha-${lado}`;
      boton.textContent = simbolo;
      boton.setAttribute("aria-label", descripcion);
      marco.append(boton);
      return boton;
    }

    const flechaIzquierda = crearFlecha("izquierda", "‹", "Mostrar indicador anterior");
    const flechaDerecha = crearFlecha("derecha", "›", "Mostrar indicador siguiente");
    const botones = [anterior, siguiente, flechaIzquierda, flechaDerecha];

    const cache = new Map();
    let inicio = 0;
    let visibles = 0;
    let ocupado = false;
    let operacion = 0;
    const movimientoReducido = window.matchMedia?.("(prefers-reduced-motion: reduce)")?.matches;

    function cantidadVisible() {
      const valor = parseInt(getComputedStyle(marco).getPropertyValue("--gs-visible"), 10);
      return Math.min(items.length, Number.isFinite(valor) && valor > 0 ? valor : 4);
    }

    function indices(inicioActual, cantidad) {
      return Array.from({ length: cantidad }, (_, i) => (inicioActual + i) % items.length);
    }

    function obtenerTarjeta(item) {
      if (!cache.has(item.clave)) {
        cache.set(item.clave, crearTarjetaIndicador(item, nivel).catch(error => {
          console.warn("[GeoSocial] Tarjeta no disponible:", item.clave, error);
          return null;
        }));
      }
      return cache.get(item.clave);
    }

    function clonar(card) {
      return card
        ? card.cloneNode(true)
        : crearElemento("div", "Sin datos disponibles.", "gs-panorama-espera");
    }

    function actualizarNavegacion() {
      contador.textContent = `${inicio + 1} de ${items.length} · ${visibles} visibles`;
      botones.forEach(boton => { boton.disabled = ocupado || items.length <= visibles; });
    }

    async function pintarInicial() {
      const actual = ++operacion;
      ocupado = true;
      visibles = cantidadVisible();
      actualizarNavegacion();
      contenedor.replaceChildren(...indices(inicio, visibles).map(() =>
        crearElemento("div", "Consultando indicador…", "gs-panorama-espera")
      ));
      const tarjetas = await Promise.all(
        indices(inicio, visibles).map(i => obtenerTarjeta(items[i]))
      );
      if (actual !== operacion || generacion !== generacionPanorama) return;
      contenedor.replaceChildren(...tarjetas.map(clonar));
      ocupado = false;
      actualizarNavegacion();
    }

    async function mover(direccion) {
      if (ocupado || items.length <= visibles || generacion !== generacionPanorama) return;
      ocupado = true;
      const actual = ++operacion;
      actualizarNavegacion();

      const siguienteInicio = (inicio + direccion + items.length) % items.length;
      const indiceEntrante = direccion > 0
        ? (inicio + visibles) % items.length
        : siguienteInicio;
      const entrante = await obtenerTarjeta(items[indiceEntrante]);
      if (actual !== operacion || generacion !== generacionPanorama) return;

      const elementoEntrante = clonar(entrante);
      if (direccion > 0) contenedor.append(elementoEntrante);
      else contenedor.prepend(elementoEntrante);

      // Desplazamiento real de una tarjeta + separación, sin desvanecimiento.
      const ancho = contenedor.children[0].getBoundingClientRect().width;
      const separacion = parseFloat(getComputedStyle(contenedor).columnGap) || 0;
      const paso = ancho + separacion;

      if (!movimientoReducido && contenedor.animate && paso > 0) {
        const origen = direccion > 0 ? 0 : -paso;
        const destino = direccion > 0 ? -paso : 0;
        const animacion = contenedor.animate([
          { transform: `translateX(${origen}px)` },
          { transform: `translateX(${destino}px)` }
        ], {
          duration: 420,
          easing: "cubic-bezier(.22,.61,.36,1)",
          fill: "forwards"
        });
        try { await animacion.finished; } catch (_) { /* Cancelación de vista */ }
        if (actual !== operacion || generacion !== generacionPanorama) return;
        // La mutación y la cancelación ocurren juntas antes del próximo repintado.
        if (direccion > 0) contenedor.firstElementChild.remove();
        else contenedor.lastElementChild.remove();
        animacion.cancel();
      } else {
        if (direccion > 0) contenedor.firstElementChild.remove();
        else contenedor.lastElementChild.remove();
      }

      inicio = siguienteInicio;
      ocupado = false;
      actualizarNavegacion();
    }

    anterior.addEventListener("click", () => void mover(-1));
    siguiente.addEventListener("click", () => void mover(1));
    flechaIzquierda.addEventListener("click", () => void mover(-1));
    flechaDerecha.addEventListener("click", () => void mover(1));

    // Mantener una, dos, tres o cuatro tarjetas según el ancho disponible.
    const observador = new ResizeObserver(() => {
      if (!marco.isConnected) { observador.disconnect(); return; }
      if (!ocupado && cantidadVisible() !== visibles) void pintarInicial();
    });
    observador.observe(marco);
    void pintarInicial();
  }

  async function cargarPanorama() {
    const generacion = ++generacionPanorama;
    panorama.querySelectorAll(".gs-panorama-error").forEach(n => n.remove());
    try {
      const respuesta = await fetch("/api/catalogo/indicadores", {
        cache: "no-store"
      });
      if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
      const datos = await respuesta.json();
      if (generacion !== generacionPanorama) return;
      const catalogo = datos.indicadores || [];

      const censales = ordenarCatalogo(
        catalogo.filter(i => i.fuente === "censo" &&
          Number(i.anio) === 2020 && i.niveles?.includes("ageb")),
        ["pobtot", "psinder", "vph_aguafv", "vph_nodren"]
      );
      const encuestas = ordenarCatalogo(
        catalogo.filter(i => i.fuente === "eic" &&
          Number(i.anio) === 2025 && i.niveles?.includes("municipio")),
        ["sin_comida", "desplazamiento_inseguridad",
         "dificultad_grave_caminar", "inasistencia_6a14"]
      );

      montarCarrusel(contenedorCenso, censales, "ageb", generacion);
      montarCarrusel(contenedorEic, encuestas, "municipio", generacion);
    } catch (error) {
      if (generacion !== generacionPanorama) return;
      mensaje(contenedorCenso, `No se pudo cargar el panorama: ${error.message}`);
      mensaje(contenedorEic, "Sin información disponible.");
    }
  }

  document.addEventListener("geosocial:sesion", () => {
    void cargarPanorama();
  });

  document.addEventListener("geosocial:datos-actualizados", () => {
    void cargarPanorama();
  });

  void cargarPanorama();
});
