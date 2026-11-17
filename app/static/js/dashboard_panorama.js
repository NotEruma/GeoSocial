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

    if (barras.length) {
      const grafica = document.createElement("div");
      grafica.className = "gs-panorama-barras";

      const maximo = maximoEscala ??
        Math.max(...barras.map(b => b.valor), 1);

      for (const item of barras) {
        const fila = document.createElement("div");
        fila.className = "gs-panorama-barra-fila";

        const etiqueta = crearElemento(
          "span",
          item.etiqueta,
          "gs-panorama-barra-etiqueta"
        );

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

  function seleccionar(items, expresiones, cantidad) {
    const puntuacion = item => {
      const nombre = `${item.nombre} ${item.grupo}`.toLowerCase();

      return expresiones.reduce(
        (total, regex) => total + (regex.test(nombre) ? 1 : 0),
        0
      );
    };

    return [...items]
      .sort((a, b) =>
        puntuacion(b) - puntuacion(a) ||
        a.nombre.localeCompare(b.nombre, "es")
      )
      .slice(0, cantidad);
  }

  async function renderizarIndicador(
    item,
    nivel,
    contenedor,
    generacion
  ) {
    const datos = await consultar(item, nivel);

    if (generacion !== generacionPanorama) return;

    const filas = (datos.resultados || []).filter(
      fila =>
        typeof fila.valor === "number" &&
        Number.isFinite(fila.valor)
    );

    if (!filas.length) return;


  if (nivel === "municipio") {
    const fila = filas[0];

    contenedor.append(
      tarjeta(
        item,
        "EIC 2025 · Coatzacoalcos",
        formato(fila.valor, item.unidad),
        "Porcentaje municipal · Referencia contextual",
        [
          {
            etiqueta: "Municipio",
            valor: fila.valor,
            texto: formato(fila.valor, item.unidad)
          }
        ],
        100
      )
    );

    return;
  }


    const ordenados = [...filas].sort(
      (a, b) => b.valor - a.valor
    );

    const mayor = ordenados[0];

    const cincoMayores = ordenados.slice(0, 5).map(fila => ({
      etiqueta: fila.cvegeo,
      valor: fila.valor,
      texto: formato(fila.valor, item.unidad)
    }));

    contenedor.append(
      tarjeta(
        item,
        `Censo 2020 · ${filas.length} AGEB con dato`,
        formato(mayor.valor, item.unidad),
        `Máximo registrado · CVEGEO ${mayor.cvegeo}`,
        cincoMayores
      )
    );
  }

  async function cargarPanorama() {
    panorama.querySelectorAll(".gs-panorama-error").forEach(
      aviso => aviso.remove()
    );
    mensaje(contenedorCenso, "Consultando indicadores censales…");
    mensaje(contenedorEic, "Consultando indicadores municipales…");
    const generacionActual = ++generacionPanorama;

    try {
      const respuesta = await fetch(
        "/api/catalogo/indicadores",
        { cache: "no-store" }
      );

      if (!respuesta.ok) {
        throw new Error(`HTTP ${respuesta.status}`);
      }

      const datos = await respuesta.json();
      const catalogo = datos.indicadores || [];
      if (generacionActual !== generacionPanorama) return;

      const clavesCenso = [
        "pobtot",
        "psinder",
        "vph_aguafv",
        "vph_nodren"
      ];

      const clavesEic = [
        "sin_comida",
        "desplazamiento_inseguridad",
        "dificultad_grave_caminar",
        "inasistencia_6a14"
      ];

      const censales = clavesCenso
        .map(clave => catalogo.find(item =>
          item.fuente === "censo" &&
          Number(item.anio) === 2020 &&
          item.clave === clave &&
          item.niveles?.includes("ageb")
        ))
        .filter(Boolean);

      const encuestas = clavesEic
        .map(clave => catalogo.find(item =>
          item.fuente === "eic" &&
          Number(item.anio) === 2025 &&
          item.clave === clave &&
          item.niveles?.includes("municipio")
        ))
        .filter(Boolean);

      contenedorCenso.replaceChildren();
      contenedorEic.replaceChildren();

        const tareas = [
        ...censales.map(i =>
            renderizarIndicador(
            i, "ageb", contenedorCenso, generacionActual
            )
        ),
        ...encuestas.map(i =>
            renderizarIndicador(
            i, "municipio", contenedorEic, generacionActual
            )
        )
        ];

      const resultados = await Promise.allSettled(tareas);
        if (generacionActual !== generacionPanorama) return;
      if (!contenedorCenso.children.length) {
        mensaje(contenedorCenso, "Sin resultados censales disponibles.");
      }

      if (!contenedorEic.children.length) {
        mensaje(contenedorEic, "Sin resultados EIC disponibles.");
      }

      const fallos = resultados
        .map((resultado, indice) => ({
          resultado,
          indice
        }))
        .filter(({ resultado }) =>
          resultado.status === "rejected"
        );

      if (fallos.length > 0) {
        console.warn(
          "[GeoSocial] Consultas de panorama fallidas:",
          fallos.map(({ resultado, indice }) => ({
            consulta: indice + 1,
            error: resultado.reason?.message ||
                  String(resultado.reason)
          }))
        );

        const aviso = crearElemento(
          "p",
          `${fallos.length} de ${resultados.length} resúmenes ` +
          "no pudieron consultarse. Revisa la consola para ver el motivo.",
          "gs-panorama-nota gs-panorama-error"
        );

        panorama.append(aviso);
      }

    } catch (error) {
      if (generacionActual !== generacionPanorama) return;
        mensaje(
        contenedorCenso,
        `No se pudo cargar el panorama: ${error.message}`
      );
      mensaje(contenedorEic, "Sin información disponible.");
    }
  }

  document.addEventListener("geosocial:sesion", () => {
    void cargarPanorama();
  });

  void cargarPanorama();
});
