"use strict";

function iniciarGeoSocialMapa() {
  const buscar = id => document.getElementById(id);
  const mapElement = buscar("geosocialMap");
  const fuenteSelect = buscar("mapFuente");
  const anioSelect = buscar("mapAnio");
  const categoriaSelect = buscar("mapCategoria");
  const nivelSelect = buscar("mapNivel");
  const buscarInput = buscar("mapBuscar");
  const listaIndicadores = buscar("mapIndicadoresLista");
  const limpiarBtn = buscar("mapLimpiarIndicadores");
  const seleccionEstado = buscar("mapSeleccionEstado");
  const ficha = buscar("mapFicha");
  const estado = buscar("mapStatus");

  const elementos = [
    mapElement, fuenteSelect, anioSelect, categoriaSelect,
    nivelSelect, buscarInput, listaIndicadores, limpiarBtn,
    seleccionEstado, ficha, estado
  ];

  if (elementos.some(elemento => !elemento)) {
    console.error("[GeoSocial Mapa] Faltan controles del mapa.");
    return;
  }

  if (typeof L === "undefined") {
    estado.textContent = "Leaflet no está disponible.";
    return;
  }

  const mapa = L.map("geosocialMap").setView(
    [18.145, -94.43], 12
  );

  L.tileLayer(
    "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
    {
      attribution: "&copy; OpenStreetMap contributors",
      maxZoom: 19
    }
  ).addTo(mapa);

  let contenidoLeyenda = null;

  const controlLeyenda = L.control({
    position: "bottomright"
  });

  controlLeyenda.onAdd = () => {
    const contenedor = L.DomUtil.create(
      "div",
      "gs-map-leyenda"
    );

    contenidoLeyenda = contenedor;

    const titulo = document.createElement("strong");
    titulo.className = "gs-map-leyenda-titulo";

    const rangos = [
      ["#43A047", "Muy bajo"],
      ["#AED581", "Bajo"],
      ["#FBC02D", "Medio"],
      ["#EF6C00", "Alto"],
      ["#C62828", "Muy alto"]
    ];

    const lista = document.createElement("div");
    lista.className = "gs-map-leyenda-lista";

    for (const [color, etiqueta] of rangos) {
      const fila = document.createElement("div");
      fila.className = "gs-map-leyenda-fila";

      const muestra = document.createElement("span");
      muestra.className = "gs-map-leyenda-color";
      muestra.style.backgroundColor = color;

      const texto = document.createElement("span");
      texto.textContent = etiqueta;

      fila.append(muestra, texto);
      lista.append(fila);
    }

    const nota = document.createElement("small");
    nota.textContent =
      "Intensidad relativa; no es un índice validado.";

    contenedor.append(titulo, lista, nota);

    contenedor._titulo = titulo;

    L.DomEvent.disableClickPropagation(contenedor);
    L.DomEvent.disableScrollPropagation(contenedor);

    return contenedor;
  };

  controlLeyenda.addTo(mapa);

  function actualizarLeyenda(modo = "combinado") {
    if (!contenidoLeyenda) return;

    contenidoLeyenda.style.display =
      modo === "eic" ? "none" : "";

    contenidoLeyenda._titulo.textContent =
      modo === "individual"
        ? "Intensidad del indicador"
        : "Concentración relativa";
  }

  document.addEventListener(
    "geosocial:mapa-visible",
    () => mapa.invalidateSize()
  );

  const panelMapa = mapElement.closest(".gs-map-section");

  const panelInfo = document.createElement("section");
  panelInfo.className = "gs-map-info-derecha";
  panelInfo.hidden = true;
  panelInfo.setAttribute("aria-label", "Información de la zona");

  panelMapa.append(panelInfo);

  let catalogo = [];
  let seleccionados = new Set();
  let capaActual = null;
  let tipoCapa = null;
  let claveCapa = null;
  let solicitudActual = null;
  let secuencia = 0;
  let puntuaciones = new Map();
  let zonaResaltada = null;
  let zonaPendiente = null;
  let catalogoListo = false;
  let turnoLocalizacion = 0;

  const cacheGeografico = new Map();

  const numero = (valor, decimales = 3) =>
    Number(valor).toLocaleString("es-MX", {
      maximumFractionDigits: decimales
    });

  function elemento(tag, contenido = "", clase = "") {
    const nodo = document.createElement(tag);
    nodo.className = clase;
    nodo.textContent = contenido;
    return nodo;
  }

  function opciones(select, items, preferido = null) {
    const anterior = preferido ?? select.value;

    select.replaceChildren();

    for (const item of items) {
      const option = document.createElement("option");
      option.value = String(item.valor);
      option.textContent = item.nombre;
      select.append(option);
    }

    if (items.some(item => String(item.valor) === anterior)) {
      select.value = anterior;
    }
  }

  function disponiblesFuente() {
    return catalogo.filter(item =>
      item.fuente === fuenteSelect.value &&
      String(item.anio) === anioSelect.value
    );
  }

  function indicadoresActivos() {
    const disponibles = disponiblesFuente();

    return seleccionados.size
      ? disponibles.filter(item => seleccionados.has(item.clave))
      : disponibles;
  }

  function cerrarInfo() {
    panelInfo.hidden = true;
    panelInfo.replaceChildren();
  }

  function limpiarCapa() {
    zonaResaltada = null;
    if (capaActual) mapa.removeLayer(capaActual);

    capaActual = null;
    tipoCapa = null;
    claveCapa = null;
    cerrarInfo();
  }

  function actualizarAnios() {
    seleccionados.clear();

    const anios = [...new Set(
      catalogo
        .filter(item => item.fuente === fuenteSelect.value)
        .map(item => item.anio)
    )].sort((a, b) => b - a);

    opciones(
      anioSelect,
      anios.map(anio => ({
        valor: anio,
        nombre: String(anio)
      }))
    );

    actualizarCategorias();
  }

  function actualizarCategorias() {
    const grupos = [...new Set(
      disponiblesFuente().map(item => item.grupo)
    )].filter(Boolean).sort();

    opciones(categoriaSelect, [
      { valor: "todas", nombre: "Todas las categorías" },
      ...grupos.map(grupo => ({
        valor: grupo,
        nombre: grupo
      }))
    ]);

    actualizarNivel();
    pintarLista();
  }

  function actualizarNivel() {
    const esEic = fuenteSelect.value === "eic";

    opciones(
      nivelSelect,
      esEic
        ? [{ valor: "municipio", nombre: "Municipio (resumen)" }]
        : [
            { valor: "ageb", nombre: "AGEB urbana" },
            { valor: "manzana", nombre: "Manzana" }
          ]
    );

    nivelSelect.disabled = esEic;
  }

  function pintarLista() {
    const texto = buscarInput.value
      .trim()
      .toLocaleLowerCase("es-MX");

    const disponibles = disponiblesFuente();

    const visibles = disponibles.filter(item =>
      (categoriaSelect.value === "todas" ||
        item.grupo === categoriaSelect.value) &&
      item.nombre.toLocaleLowerCase("es-MX").includes(texto)
    );

    listaIndicadores.replaceChildren();

    if (!visibles.length) {
      listaIndicadores.append(
        elemento("p", "Sin coincidencias.", "gs-map-lista-vacia")
      );
    }

    for (const item of visibles) {
      const fila = document.createElement("label");
      fila.className = "gs-map-indicador-opcion";

      const casilla = document.createElement("input");
      casilla.type = "checkbox";
      casilla.value = item.clave;
      casilla.checked = seleccionados.has(item.clave);

      casilla.addEventListener("change", () => {
        if (casilla.checked) {
          seleccionados.add(item.clave);
        } else {
          seleccionados.delete(item.clave);
        }

        actualizarEstadoSeleccion();
        void cargarSeleccion();
      });

      fila.append(
        casilla,
        elemento("span", item.nombre)
      );

      listaIndicadores.append(fila);
    }

    actualizarEstadoSeleccion();
  }

  function actualizarEstadoSeleccion() {
    const total = disponiblesFuente().length;
    const elegidos = seleccionados.size;

    seleccionEstado.textContent = elegidos
      ? `${elegidos} indicador(es) seleccionado(s) de ${total}.`
      : `Todos los indicadores (${total}).`;

    limpiarBtn.textContent = elegidos ? "Usar todos" : "Todos";
  }

  limpiarBtn.addEventListener("click", () => {
    seleccionados.clear();
    pintarLista();
    void cargarSeleccion();
  });

  function colorIndividual(valor, maximo) {
    if (
      valor == null ||
      !Number.isFinite(valor) ||
      !Number.isFinite(maximo)
    ) {
      return "#CBD5E1";
    }

    const p = maximo > 0
      ? Math.max(0, Math.min(valor / maximo, 1))
      : 0;

    if (p >= 0.80) return "#C62828";
    if (p >= 0.60) return "#EF6C00";
    if (p >= 0.40) return "#FBC02D";
    if (p >= 0.20) return "#AED581";

    return "#43A047";               
  }

  function colorCombinado(puntuacion) {
    if (puntuacion == null) return "#CBD5E1";
    return colorIndividual(puntuacion, 100);
  }

  function calcularPercentiles(geojson, claves) {
    const features = geojson.features || [];
    const percentiles = new Map();

    for (const clave of claves) {
      const valores = features
        .map(f => f.properties?.indicadores?.[clave])
        .filter(v => typeof v === "number" &&
                     Number.isFinite(v))
        .sort((a, b) => a - b);

      const posiciones = new Map();

      for (let i = 0; i < valores.length;) {
        let fin = i + 1;

        while (fin < valores.length &&
               valores[fin] === valores[i]) {
          fin++;
        }

        const rangoMedio = (i + fin - 1) / 2;
        const percentil = valores.length > 1
          ? rangoMedio / (valores.length - 1) * 100
          : 50;

        posiciones.set(valores[i], percentil);
        i = fin;
      }

      percentiles.set(clave, posiciones);
    }

    const resultados = new Map();

    for (const feature of features) {
      const props = feature.properties || {};
      const puntos = [];

      for (const clave of claves) {
        const valor = props.indicadores?.[clave];

        if (typeof valor !== "number" ||
            !Number.isFinite(valor)) {
          continue;
        }

        const percentil = percentiles.get(clave)?.get(valor);

        if (percentil !== undefined) {
          puntos.push(percentil);
        }
      }

      const minimo = Math.ceil(claves.length * .7);

      resultados.set(props.cvegeo, {
        puntuacion: puntos.length >= minimo
          ? puntos.reduce((a, b) => a + b, 0) / puntos.length
          : null,
        disponibles: puntos.length,
        solicitados: claves.length
      });
    }

    return resultados;
  }

  function mostrarFicha({
    titulo,
    clave,
    periodo,
    registros,
    nota = "",
    puntuacion = null
  }) {
    panelInfo.replaceChildren();

    const encabezado = elemento(
      "div", "", "gs-map-info-encabezado"
    );

    const textos = elemento("div");
    textos.append(
      elemento("h3", titulo),
      elemento(
        "p",
        `CVEGEO: ${clave} · ${periodo}`,
        "gs-map-info-clave"
      )
    );

    const cerrar = document.createElement("button");
    cerrar.type = "button";
    cerrar.className = "gs-map-info-cerrar";
    cerrar.textContent = "×";
    cerrar.setAttribute("aria-label", "Cerrar información");
    cerrar.addEventListener("click", cerrarInfo);

    encabezado.append(textos, cerrar);
    panelInfo.append(encabezado);

    if (puntuacion) {
      const resumen = elemento(
        "div", "", "gs-map-info-resumen"
      );

      resumen.append(
        elemento(
          "strong",
          puntuacion.puntuacion == null
            ? "Sin puntuación"
            : `${numero(puntuacion.puntuacion, 1)} / 100`
        ),
        elemento(
          "span",
          `Posición media relativa · ${puntuacion.disponibles} ` +
          `de ${puntuacion.solicitados} indicadores con dato`
        )
      );

      panelInfo.append(resumen);
    }

    const cuadrícula = elemento(
      "div", "", "gs-map-info-cuadricula"
    );

    for (const registro of registros) {
      const celda = elemento(
        "div", "", "gs-map-info-dato"
      );

      const valor = registro.valor;
      const textoValor =
        typeof valor === "number" && Number.isFinite(valor)
          ? numero(valor, registro.porcentaje ? 3 : 0) +
            (registro.porcentaje ? " %" : "")
          : "Sin dato";

      celda.append(
        elemento("span", registro.nombre),
        elemento("strong", textoValor)
      );

      cuadrícula.append(celda);
    }

    panelInfo.append(cuadrícula);

    if (nota) {
      panelInfo.append(
        elemento("p", nota, "gs-map-info-nota")
      );
    }

    panelInfo.hidden = false;

    panelInfo.getAnimations().forEach(animacion => animacion.cancel());

    const movimientoReducido = window.matchMedia(
      "(prefers-reduced-motion: reduce)"
    ).matches;

    if (!movimientoReducido) {
      panelInfo.animate(
        [
          {
            opacity: 0,
            transform: "translateX(16px)"
          },
          {
            opacity: 1,
            transform: "translateX(0)"
          }
        ],
        {
          duration: 260,
          easing: "ease-out"
        }
      );
    }
  }

  function mostrarZona(feature, nivel) {
    const props = feature.properties || {};
    const activos = indicadoresActivos();
    const seleccionSimple =
      seleccionados.size === 1 && activos.length === 1;

    const registros = activos.map(item => ({
      nombre: item.nombre,
      valor: props.indicadores?.[item.clave] ?? null,
      porcentaje: false
    }));

    mostrarFicha({
      titulo: nivel === "ageb" ? "AGEB urbana" : "Manzana urbana",
      clave: props.cvegeo || "Sin clave",
      periodo: "Censo 2020",
      registros,
      puntuacion: seleccionSimple
        ? null
        : puntuaciones.get(props.cvegeo),
      nota: seleccionSimple
        ? "Valor absoluto del indicador seleccionado."
        : "Comparación relativa entre unidades del mismo nivel. " +
          "No es una tasa ni un índice de vulnerabilidad."
    });
  }

  function estiloZona(feature, nivel, maximo) {
    const props = feature.properties || {};
    const activos = indicadoresActivos();
    const simple =
      seleccionados.size === 1 && activos.length === 1;

    const relleno = simple
      ? colorIndividual(
          props.indicadores?.[activos[0].clave],
          maximo
        )
      : colorCombinado(
          puntuaciones.get(props.cvegeo)?.puntuacion
        );

    return {
      color: "#FFFFFF",
      weight: nivel === "manzana" ? .4 : 1,
      opacity: .9,
      fillColor: relleno,
      fillOpacity: .72
    };
  }

  function aplicarEstilosCenso(geojson, nivel) {
    const activos = indicadoresActivos();

    if (!activos.length) return;

    const simple =
      seleccionados.size === 1 && activos.length === 1;
    actualizarLeyenda(simple ? "individual" : "combinado");
    let maximo = 0;

    if (simple) {
      const clave = activos[0].clave;

      maximo = Math.max(
        0,
        ...(geojson.features || []).map(
          f => f.properties?.indicadores?.[clave] ?? 0
        )
      );

      puntuaciones = new Map();
    } else {
      puntuaciones = calcularPercentiles(
        geojson,
        activos.map(item => item.clave)
      );
    }


    const estilo = feature =>
      estiloZona(feature, nivel, maximo);

    if (
      capaActual &&
      tipoCapa === "censo" &&
      claveCapa === `${anioSelect.value}:${nivel}`
    ) {

      capaActual.setStyle(estilo);
      zonaResaltada = null;

    } else {
      limpiarCapa();

      capaActual = L.geoJSON(geojson, {
        style: estilo,

        onEachFeature: (feature, layer) => {
          layer.on("click", () => {
            if (
              zonaResaltada &&
              zonaResaltada !== layer &&
              capaActual
            ) {
              capaActual.resetStyle(zonaResaltada);
            }

            zonaResaltada = layer;
            layer.setStyle({
              color: "#7C3AED",
              weight: nivel === "manzana" ? 3 : 4,
              opacity: 1,
              fillOpacity: .85,
              dashArray: "6 3"
            });

            layer.bringToFront();

            mostrarZona(feature, nivel);
          });
        }
      }).addTo(mapa);

      tipoCapa = "censo";
      claveCapa = `${anioSelect.value}:${nivel}`;

      if (capaActual.getLayers().length) {
        mapa.invalidateSize();

        mapa.fitBounds(capaActual.getBounds(), {
          paddingTopLeft: [30, 70],
          paddingBottomRight: [30, 100],
          maxZoom: 13
        });
      }
    }

    ficha.textContent = simple
      ? "Haz clic en una zona para consultar el indicador seleccionado."
      : "Haz clic en una zona para consultar los indicadores y su puntuación relativa.";

    estado.textContent = simple
      ? `${geojson.features.length} polígonos · Coloreado por ${activos[0].nombre}.`
      : `${geojson.features.length} polígonos · ` +
        `Comparación relativa de ${activos.length} indicadores.`;
  }

  async function cargarCenso(turno, signal) {
    const nivel = nivelSelect.value;
    const clave = `${anioSelect.value}:${nivel}`;

    let geojson = cacheGeografico.get(clave);

    if (!geojson) {
      const parametros = new URLSearchParams({
        nivel,
        anio: anioSelect.value,
        indicador: "",
        limit: "10000"
      });

      estado.textContent = "Cargando cartografía censal…";

      const respuesta = await fetch(
        `/api/mapa?${parametros}`,
        { signal, cache: "no-store" }
      );

      if (!respuesta.ok) {
        throw new Error(`HTTP ${respuesta.status}`);
      }

      geojson = await respuesta.json();
      cacheGeografico.set(clave, geojson);
    }

    if (turno !== secuencia) return;

    aplicarEstilosCenso(geojson, nivel);
  }

  async function cargarEic(turno, signal) {
    limpiarCapa();
    actualizarLeyenda("eic");
    const token = window.GeoSocialSesion?.token?.();

    if (!token) {
      ficha.textContent =
        "Inicia sesión con una cuenta autorizada para consultar la EIC.";
      estado.textContent = "Consulta restringida.";
      return;
    }

    estado.textContent = "Consultando referencia municipal…";

    const respuesta = await fetch(
      "/api/encuestas/eic2025/indicadores?cvegeo=30039",
      {
        signal,
        cache: "no-store",
        headers: { Authorization: `Bearer ${token}` }
      }
    );

    if (!respuesta.ok) {
      throw new Error(`HTTP ${respuesta.status}`);
    }

    const datos = await respuesta.json();

    if (turno !== secuencia) return;

    const activos = indicadoresActivos();

    const registros = (datos.indicadores || [])
      .filter(item =>
        activos.some(activo =>
          activo.clave === item.clave_indicador
        )
      )
      .map(item => {
        const meta = activos.find(
          activo => activo.clave === item.clave_indicador
        );

        return {
          nombre: meta?.nombre || item.nombre_indicador ||
                  item.clave_indicador,
          valor: item.porcentaje == null
            ? null
            : Number(item.porcentaje),
          porcentaje: true
        };
      });

    const marcador = L.circleMarker(
      [18.145, -94.43],
      {
        radius: 12,
        color: "#176E6A",
        weight: 3,
        fillColor: "#5FC7C1",
        fillOpacity: .85
      }
    );

    marcador.on("click", () => {
      mostrarFicha({
        titulo: "Coatzacoalcos · Referencia municipal",
        clave: "30039",
        periodo: "EIC 2025",
        registros,
        nota:
          "Indicadores derivados de microdatos. Sin medidas de " +
          "precisión muestral calculadas por GeoSocial. " +
          "No se desagregan por AGEB o manzana."
      });
    });

    capaActual = marcador.addTo(mapa);
    tipoCapa = "eic";

    mapa.setView([18.145, -94.43], 12);

    ficha.textContent =
      "Haz clic en el marcador para consultar la referencia municipal.";

    estado.textContent =
      `${registros.length} indicadores municipales disponibles.`;
  }

  async function cargarSeleccion() {
    solicitudActual?.abort();
    solicitudActual = new AbortController();

    const turno = ++secuencia;
    const { signal } = solicitudActual;

    cerrarInfo();

    try {
      if (fuenteSelect.value === "eic") {
        await cargarEic(turno, signal);
      } else {
        await cargarCenso(turno, signal);
      }
    } catch (error) {
      if (error.name === "AbortError" || turno !== secuencia) {
        return;
      }

      console.error("[GeoSocial Mapa]", error);
      estado.textContent = `Error: ${error.message}`;
      ficha.textContent = "No se pudo actualizar el mapa.";
    }
  }

  fuenteSelect.addEventListener("change", () => {
    seleccionados.clear();
    buscarInput.value = "";
    actualizarAnios();
    void cargarSeleccion();
  });

  anioSelect.addEventListener("change", () => {
    seleccionados.clear();
    actualizarCategorias();
    void cargarSeleccion();
  });

  categoriaSelect.addEventListener("change", pintarLista);
  buscarInput.addEventListener("input", pintarLista);

  nivelSelect.addEventListener(
    "change", () => void cargarSeleccion()
  );

  document.addEventListener("geosocial:sesion", () => {
    if (fuenteSelect.value === "eic") {
      void cargarSeleccion();
    }
  });

  async function localizarZona(destino) {
    const nivel = destino?.nivel;
    const cvegeo = String(destino?.cvegeo ?? "").trim().toUpperCase();
    if (!["ageb", "manzana"].includes(nivel) ||
        !/^[0-9A-Z]{10,20}$/.test(cvegeo)) return;

    const orden = ++turnoLocalizacion;
    if (!catalogoListo) {
      zonaPendiente = { ...destino, nivel, cvegeo };
      return;
    }

    fuenteSelect.value = "censo";
    actualizarAnios();
    anioSelect.value = "2020";
    actualizarCategorias();
    nivelSelect.value = nivel;
    buscarInput.value = "";
    categoriaSelect.value = "todas";
    seleccionados.clear();

    const indicador = String(destino.indicador || "");
    if (indicador && disponiblesFuente().some(i => i.clave === indicador)) {
      seleccionados.add(indicador);
    }
    pintarLista();
    estado.textContent = `Localizando ${nivel.toUpperCase()} ${cvegeo}…`;
    mapa.invalidateSize();
    await cargarSeleccion();
    if (orden !== turnoLocalizacion) return;

    if (tipoCapa !== "censo" || !capaActual) {
      estado.textContent = "No se pudo cargar la cartografía de la zona.";
      return;
    }

    let encontrada = null;
    capaActual.eachLayer(layer => {
      if (String(layer.feature?.properties?.cvegeo ?? "").toUpperCase() === cvegeo) {
        encontrada = layer;
      }
    });

    if (!encontrada) {
      cerrarInfo();
      estado.textContent = `La zona ${cvegeo} no figura en la cartografía disponible.`;
      return;
    }

    zonaResaltada = encontrada;
    encontrada.setStyle({
      color: "#7C3AED",
      weight: nivel === "manzana" ? 3 : 4,
      opacity: 1,
      fillOpacity: .85,
      dashArray: "6 3"
    });
    encontrada.bringToFront();

    const anchoMapa = mapa.getSize().x;
    const margen = Math.min(100, Math.round(anchoMapa * .08));
    mapa.flyToBounds(encontrada.getBounds(), {
      padding: [margen, 45],
      maxZoom: nivel === "manzana" ? 17 : 15,
      duration: .7,
      animate: !window.matchMedia("(prefers-reduced-motion: reduce)").matches
    });
    mostrarZona(encontrada.feature, nivel);
    estado.textContent = `${nivel === "ageb" ? "AGEB" : "Manzana"} ${cvegeo} localizada y resaltada.`;
  }

  document.addEventListener("geosocial:localizar-zona", evento => {
    void localizarZona(evento.detail);
  });

  async function iniciar() {
    estado.textContent = "Cargando catálogo…";

    try {
      const respuesta = await fetch(
        "/api/catalogo/indicadores",
        { cache: "no-store" }
      );

      if (!respuesta.ok) {
        throw new Error(`HTTP ${respuesta.status}`);
      }

      const datos = await respuesta.json();
      catalogo = datos.indicadores || [];
      catalogoListo = true;

      const fuentes = [...new Set(
        catalogo.map(item => item.fuente)
      )];

      opciones(
        fuenteSelect,
        fuentes.map(fuente => ({
          valor: fuente,
          nombre: fuente === "censo"
            ? "Censo INEGI"
            : "Encuesta Intercensal"
        })),
        fuentes.includes("censo") ? "censo" : fuentes[0]
      );

      actualizarAnios();
      if (zonaPendiente) {
        const pendiente = zonaPendiente;
        zonaPendiente = null;
        void localizarZona(pendiente);
      } else {
        void cargarSeleccion();
      }

    } catch (error) {
      console.error(error);
      estado.textContent =
        `No se pudo cargar el catálogo: ${error.message}`;
    }
  }
  document.addEventListener("geosocial:datos-actualizados", () => {
    cacheGeografico.clear();
    void iniciar();
  });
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