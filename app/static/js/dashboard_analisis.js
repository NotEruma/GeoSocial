
"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const panorama = document.getElementById("gsDashboardPanorama");
  if (!panorama || document.getElementById("gsAnalisisVisual")) return;

  const seccion = document.createElement("section");
  seccion.id = "gsAnalisisVisual";

  seccion.innerHTML = `
    <div class="gs-analisis-encabezado">
      <h3>Zonas con mayor concentración relativa de carencias</h3>
      <p>Clasificación exploratoria de AGEB y manzanas urbanas con coincidencia de valores altos en indicadores sociales.</p>
    </div>
    <div class="gs-analisis-grid" data-analisis="graficas"></div>
    <p class="gs-analisis-nota">
      Censo 2020. Se promedian posiciones percentilares de ocho indicadores
      censales desfavorables, con al menos 70 % de valores disponibles.
      Los resultados se calculan independientemente para AGEB y manzanas.
      Son puntuaciones exploratorias basadas en valores absolutos,
      sensibles al tamaño de las unidades; no representan tasas ni un
      índice de vulnerabilidad social validado.
    </p>
  `;

  panorama.append(seccion);

  const contenedor = seccion.querySelector(
    '[data-analisis="graficas"]'
  );

  const configuracion = [
    { fuente: "censo", anio: 2020, nivel: "ageb", tipo: "concentracion" },
    { fuente: "censo", anio: 2020, nivel: "manzana", tipo: "concentracion" }
  ];

  const numero = valor => Number(valor).toLocaleString(
    "es-MX",
    { maximumFractionDigits: 2 }
  );

  function elemento(tag, contenido, clase = "") {
    const el = document.createElement(tag);
    el.className = clase;
    el.textContent = contenido;
    return el;
  }

  function grafica(titulo, subtitulo, filas, maximo = null) {
    const card = document.createElement("article");
    card.className = "gs-analisis-card";

    card.append(
      elemento("h4", titulo),
      elemento("p", subtitulo, "gs-analisis-subtitulo")
    );

    const barras = elemento("div", "", "gs-analisis-barras");

    const escala = maximo ??
      Math.max(1, ...filas.map(fila => fila.valor));

    for (const fila of filas) {
      const grupo = elemento("div", "", "gs-analisis-grupo");

      const cabecera = elemento(
        "div",
        "",
        "gs-analisis-fila"
      );

      const etiqueta = elemento("span", "");
      if (fila.cvegeo && ["ageb", "manzana"].includes(fila.nivel)) {
        const boton = elemento("button", fila.etiqueta, "gs-cvegeo-enlace");
        boton.type = "button";
        boton.dataset.cvegeo = fila.cvegeo;
        boton.dataset.nivel = fila.nivel;
        boton.title = `Localizar ${fila.etiqueta} en el mapa`;
        boton.setAttribute("aria-label", boton.title);
        // El evento es capturado por el panorama sin duplicar escuchas.
        etiqueta.append(boton);
      } else {
        etiqueta.textContent = fila.etiqueta;
      }
      cabecera.append(etiqueta, elemento("strong", fila.texto));

      const pista = elemento(
        "div",
        "",
        "gs-analisis-pista"
      );

      const relleno = elemento(
        "div",
        "",
        "gs-analisis-relleno"
      );

      const ancho = escala > 0
        ? Math.max(0, Math.min(100, fila.valor / escala * 100))
        : 0;

      relleno.style.width = `${ancho}%`;

      pista.append(relleno);
      grupo.append(cabecera, pista);
      barras.append(grupo);
    }

    card.append(barras);
    return card;
  }

  async function cargarConcentracion(config) {
    const parametros = new URLSearchParams({ nivel: config.nivel });
    const respuesta = await fetch(`/api/mapa/concentracion?${parametros}`, {
      cache: "no-store"
    });
    if (!respuesta.ok) throw new Error(`HTTP ${respuesta.status}`);
    const datos = await respuesta.json();
    const filas = (datos.ranking || []).map(r => ({
      etiqueta: `${config.nivel === "ageb" ? "AGEB" : "Manzana"} ${r.cvegeo}`,
      cvegeo: r.cvegeo,
      nivel: config.nivel,
      valor: r.puntuacion,
      texto: `${numero(r.puntuacion)} / 100`
    }));
    if (!filas.length) return null;
    return grafica(
      config.nivel === "ageb"
        ? "AGEB con mayor concentración relativa de carencias"
        : "Manzanas con mayor concentración relativa de carencias",
      `Censo 2020 · ${datos.indicadores.length} indicadores · ` +
      `${datos.unidades_evaluadas} unidades evaluadas · 7 destacadas`,
      filas, 100
    );
  }

  let generacion = 0;

  async function cargar() {
    const actual = ++generacion;

    contenedor.replaceChildren(
      elemento(
        "p",
        "Consultando análisis complementario…",
        "gs-analisis-subtitulo"
      )
    );

    try {
      const tareas = configuracion.map(config => cargarConcentracion(config));

      const resultados = await Promise.allSettled(tareas);

      if (actual !== generacion) return;

      const tarjetas = resultados
        .filter(r => r.status === "fulfilled" && r.value)
        .map(r => r.value);

      if (tarjetas.length) {
        contenedor.replaceChildren(...tarjetas);
      } else {
        contenedor.replaceChildren(
          elemento(
            "p",
            "No hay resultados disponibles para estos análisis."
          )
        );
      }

      resultados
        .filter(r => r.status === "rejected")
        .forEach(r => console.warn(
          "[GeoSocial] Análisis visual:",
          r.reason
        ));

    } catch (error) {
      if (actual !== generacion) return;
      contenedor.replaceChildren(
        elemento(
          "p",
          `No se pudo cargar el análisis: ${error.message}`
        )
      );
    }
  }

  document.addEventListener("geosocial:sesion", cargar);
  document.addEventListener("geosocial:datos-actualizados", cargar);

  void cargar();
});
