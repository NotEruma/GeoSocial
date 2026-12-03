
"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const panorama = document.getElementById("gsDashboardPanorama");
  if (!panorama || document.getElementById("gsDashboardDestacados")) return;

  const encabezado = panorama.querySelector(".gs-panorama-encabezado");
  if (!encabezado) return;

  const seccion = document.createElement("section");
  seccion.id = "gsDashboardDestacados";

  seccion.innerHTML = `
    <div class="gs-destacados-encabezado">
      <h3>Indicadores destacados</h3>
      <p>
        Condiciones de vivienda en Coatzacoalcos.
        Encuesta Intercensal 2025.
      </p>
    </div>
    <div class="gs-destacados-grid">
      <article class="gs-destacado-card" data-card="internet">
        <h4>Acceso a internet en viviendas</h4>
        <p class="gs-destacado-subtitulo">
          Distribución porcentual municipal
        </p>
        <div data-contenido="internet" aria-live="polite">
          Consultando indicador…
        </div>
        <div class="gs-dona-navegacion" data-dona-nav hidden>
          <button type="button" data-dona="anterior">
            ‹ Anterior
          </button>

          <span data-dona="contador">1 de 5</span>

          <button type="button" data-dona="siguiente">
            Siguiente ›
          </button>
        </div>
      </article>

      <article class="gs-destacado-card" data-card="vivienda">
        <h4>Condiciones de vivienda</h4>
        <p class="gs-destacado-subtitulo">
          Comparación de cinco indicadores municipales
        </p>
        <div data-contenido="vivienda" aria-live="polite">
          Consultando indicadores…
        </div>
      </article>
    </div>

    <p class="gs-destacados-nota">
      Fuente: Encuesta Intercensal 2025, INEGI.
      Indicadores derivados de microdatos y procesados por GeoSocial.
      Son referencias municipales; el sistema no ha calculado
      medidas de precisión muestral. Los porcentajes corresponden
      a los denominadores válidos de cada indicador.
    </p>
  `;

  encabezado.after(seccion);

  const areaInternet = seccion.querySelector(
    '[data-contenido="internet"]'
  );

  const areaVivienda = seccion.querySelector(
    '[data-contenido="vivienda"]'
  );

  const indicadores = [
    {
      clave: "sin_internet",
      nombre: "Sin internet",
      titulo: "Acceso a internet en viviendas",
      complemento: "Con internet"
    },
    {
      clave: "sin_agua_entubada",
      nombre: "Sin agua entubada",
      titulo: "Acceso a agua entubada en viviendas",
      complemento: "Con agua entubada"
    },
    {
      clave: "sin_drenaje",
      nombre: "Sin drenaje",
      titulo: "Disponibilidad de drenaje en viviendas",
      complemento: "Con drenaje"
    },
    {
      clave: "sin_electricidad",
      nombre: "Sin electricidad",
      titulo: "Acceso a electricidad en viviendas",
      complemento: "Con electricidad"
    },
    {
      clave: "piso_tierra",
      nombre: "Piso de tierra",
      titulo: "Material del piso en viviendas",
      complemento: "Otros materiales de piso"
    }
  ];

  function elemento(tag, texto = "", clase = "") {
    const el = document.createElement(tag);
    el.className = clase;
    el.textContent = texto;
    return el;
  }

  const porcentaje = valor =>
    `${valor.toLocaleString("es-MX", {
      maximumFractionDigits: 2
    })} %`;

  function mensaje(contenedor, texto) {
    contenedor.replaceChildren(
      elemento("p", texto, "gs-destacado-mensaje")
    );
  }

  async function consultar(clave) {
    const parametros = new URLSearchParams({
      fuente: "eic",
      anio: "2025",
      indicador: clave,
      nivel: "municipio",
      cvegeo: "30039",
      limit: "1"
    });

    const token = window.GeoSocialSesion?.token?.();

    const respuesta = await fetch(
      `/api/indicadores/valores?${parametros}`,
      {
        headers: token
          ? { Authorization: `Bearer ${token}` }
          : {},
        cache: "no-store"
      }
    );

    if (!respuesta.ok) {
      throw new Error(`${clave}: HTTP ${respuesta.status}`);
    }

    const datos = await respuesta.json();
    const valor = datos.resultados?.[0]?.valor;

    if (
      typeof valor !== "number" ||
      !Number.isFinite(valor) ||
      valor < 0 ||
      valor > 100
    ) {
      throw new Error(`${clave}: porcentaje no disponible`);
    }

    return { clave, valor };
  }

function crearDona(indicador, valor) {
    const contenedor = elemento("div", "", "gs-dona-contenido");

    const grafica = elemento("div", "", "gs-dona-grafica");
    grafica.style.background = `conic-gradient(
      #238b86 0% ${valor}%,
      #e4eeed ${valor}% 100%
    )`;

    grafica.setAttribute("role", "img");
    grafica.setAttribute(
      "aria-label",
      `${indicador.nombre}: ${porcentaje(valor)}`
    );

    const centro = elemento("div", "", "gs-dona-centro");

    centro.append(
      elemento("strong", porcentaje(valor)),
      elemento("span", indicador.nombre)
    );

    grafica.append(centro);

    const leyenda = elemento("div", "", "gs-dona-leyenda");

    const conceptos = [
      {
        clase: "gs-dona-color-principal",
        nombre: indicador.nombre,
        valor
      },
      {
        clase: "gs-dona-color-restante",
        nombre: indicador.complemento,
        valor: 100 - valor
      }
    ];

    for (const concepto of conceptos) {
      const fila = elemento("div", "", "gs-dona-leyenda-fila");

      fila.append(
        elemento("span", "", concepto.clase),
        elemento("span", concepto.nombre),
        elemento("strong", porcentaje(concepto.valor))
      );

      leyenda.append(fila);
    }

    const nota = elemento(
      "p",
      "El complemento corresponde a las respuestas válidas " +
      "del indicador, no al total de viviendas del municipio.",
      "gs-destacado-aclaracion"
    );

    contenedor.append(grafica, leyenda, nota);
    return contenedor;
  }

  function crearComparativa(filas) {
    const grafica = elemento(
      "div",
      "",
      "gs-destacado-comparativa"
    );

    for (const fila of filas) {
      const grupo = elemento(
        "div",
        "",
        "gs-destacado-barra-grupo"
      );

      const encabezado = elemento(
        "div",
        "",
        "gs-destacado-barra-encabezado"
      );

      encabezado.append(
        elemento("span", fila.nombre),
        elemento("strong", porcentaje(fila.valor))
      );

      const pista = elemento(
        "div",
        "",
        "gs-destacado-barra-pista"
      );

      const relleno = elemento(
        "div",
        "",
        "gs-destacado-barra-relleno"
      );

      relleno.style.width = `${fila.valor}%`;

      pista.append(relleno);
      grupo.append(encabezado, pista);
      grafica.append(grupo);
    }

    grafica.append(
      elemento(
        "p",
        "Escala: 0 a 100 %. Las condiciones pueden coexistir " +
        "en una misma vivienda; sus porcentajes no se suman.",
        "gs-destacado-aclaracion"
      )
    );

    return grafica;
  }

  const tarjetaDona = seccion.querySelector('[data-card="internet"]');
  const tituloDona = tarjetaDona.querySelector("h4");
  const navegacion = tarjetaDona.querySelector("[data-dona-nav]");
  const botonAnterior = navegacion.querySelector('[data-dona="anterior"]');
  const botonSiguiente = navegacion.querySelector('[data-dona="siguiente"]');
  const contador = navegacion.querySelector('[data-dona="contador"]');

  let valoresDona = new Map();
  let indiceDona = 0;

  function mostrarDona() {
    const disponibles = indicadores.filter(
      item => valoresDona.has(item.clave)
    );

    if (!disponibles.length) {
      navegacion.hidden = true;
      mensaje(areaInternet, "Sin resultados disponibles.");
      return;
    }

    indiceDona = Math.max(
      0,
      Math.min(indiceDona, disponibles.length - 1)
    );

    const indicador = disponibles[indiceDona];
    const valor = valoresDona.get(indicador.clave);

    tituloDona.textContent = indicador.titulo;
    areaInternet.replaceChildren(
      crearDona(indicador, valor)
    );

    contador.textContent =
      `${indiceDona + 1} de ${disponibles.length}`;

    botonAnterior.disabled = indiceDona === 0;
    botonSiguiente.disabled =
      indiceDona === disponibles.length - 1;

    navegacion.hidden = false;
  }

  botonAnterior.addEventListener("click", () => {
    if (indiceDona <= 0) return;
    indiceDona--;
    mostrarDona();
  });

  botonSiguiente.addEventListener("click", () => {
    const total = indicadores.filter(
      item => valoresDona.has(item.clave)
    ).length;

    if (indiceDona >= total - 1) return;
    indiceDona++;
    mostrarDona();
  });

  let generacion = 0;

  async function cargar() {
    const actual = ++generacion;

    mensaje(areaInternet, "Consultando indicador…");
    mensaje(areaVivienda, "Consultando indicadores…");

    const resultados = await Promise.allSettled(
      indicadores.map(indicador => consultar(indicador.clave))
    );

    if (actual !== generacion) return;

    const disponibles = new Map();

    resultados.forEach((resultado, indice) => {
      if (resultado.status === "fulfilled") {
        disponibles.set(
          indicadores[indice].clave,
          resultado.value.valor
        );
      } else {
        console.warn(
          "[GeoSocial] Indicador destacado:",
          indicadores[indice].clave,
          resultado.reason
        );
      }
    });

    valoresDona = disponibles;
    indiceDona = 0;
    mostrarDona();

    const filas = indicadores
      .filter(indicador => disponibles.has(indicador.clave))
      .map(indicador => ({
        nombre: indicador.nombre,
        valor: disponibles.get(indicador.clave)
      }));

    if (filas.length) {
      areaVivienda.replaceChildren(crearComparativa(filas));
    } else {
      mensaje(areaVivienda, "Sin resultados disponibles.");
    }
  }

  document.addEventListener("geosocial:sesion", () => {
    void cargar();
  });

  document.addEventListener("geosocial:datos-actualizados", () => {
    void cargar();
  });

  void cargar();
});
