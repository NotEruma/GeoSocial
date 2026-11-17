
"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const panorama = document.getElementById("gsDashboardPanorama");
  if (!panorama || document.getElementById("gsAnalisisVisual")) return;

  const seccion = document.createElement("section");
  seccion.id = "gsAnalisisVisual";

  seccion.innerHTML = `
    <div class="gs-analisis-encabezado">
      <h3>Análisis visual complementario</h3>
      <p>Otros indicadores sociales disponibles en GeoSocial.</p>
    </div>
    <div class="gs-analisis-grid" data-analisis="graficas"></div>
    <p class="gs-analisis-nota">
      Censo 2020: valores absolutos por AGEB, no tasas de
      vulnerabilidad. EIC 2025: porcentajes municipales
      derivados de microdatos, sin medidas de precisión
      muestral calculadas por GeoSocial.
    </p>
  `;

  panorama.append(seccion);

  const contenedor = seccion.querySelector(
    '[data-analisis="graficas"]'
  );

  const configuracion = [
    {
      fuente: "censo",
      anio: 2020,
      clave: "p_60ymas",
      nivel: "ageb",
      tipo: "territorial"
    },
    {
      fuente: "censo",
      anio: 2020,
      clave: "p15ym_an",
      nivel: "ageb",
      tipo: "territorial"
    },
    {
      fuente: "eic",
      anio: 2025,
      claves: [
        "piso_tierra",
        "sin_sanitario",
        "sin_comida",
        "inasistencia_6a14"
      ],
      nivel: "municipio",
      tipo: "municipal"
    }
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

  async function solicitar(item) {
    const p = new URLSearchParams({
      fuente: item.fuente,
      anio: item.anio,
      indicador: item.clave,
      nivel: item.nivel,
      limit: "10000"
    });

    const token = window.GeoSocialSesion?.token?.();

    const respuesta = await fetch(
      `/api/indicadores/valores?${p}`,
      {
        headers: token
          ? { Authorization: `Bearer ${token}` }
          : {},
        cache: "no-store"
      }
    );

    if (!respuesta.ok) {
      throw new Error(`HTTP ${respuesta.status}`);
    }

    return respuesta.json();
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

      cabecera.append(
        elemento("span", fila.etiqueta),
        elemento("strong", fila.texto)
      );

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

  async function cargarTerritorial(config, catalogo) {
    const item = catalogo.find(i =>
      i.fuente === config.fuente &&
      Number(i.anio) === config.anio &&
      i.clave === config.clave &&
      i.niveles?.includes(config.nivel)
    );

    if (!item) return null;

    const datos = await solicitar(config);

    const filas = (datos.resultados || [])
      .filter(r => typeof r.valor === "number" &&
                   Number.isFinite(r.valor))
      .sort((a, b) => b.valor - a.valor)
      .slice(0, 7)
      .map(r => ({
        etiqueta: `AGEB ${r.cvegeo}`,
        valor: r.valor,
        texto: numero(r.valor)
      }));

    if (!filas.length) return null;

    return grafica(
      item.nombre,
      "Censo 2020 · Siete AGEB con mayores valores",
      filas
    );
  }

  async function cargarMunicipal(config, catalogo) {
    const items = config.claves
      .map(clave => catalogo.find(i =>
        i.fuente === "eic" &&
        Number(i.anio) === 2025 &&
        i.clave === clave &&
        i.niveles?.includes("municipio")
      ))
      .filter(Boolean);

    const resultados = await Promise.allSettled(
      items.map(item => solicitar({
        fuente: "eic",
        anio: 2025,
        clave: item.clave,
        nivel: "municipio"
      }))
    );

    const filas = resultados.flatMap((resultado, indice) => {
      if (resultado.status !== "fulfilled") return [];

      const valor = resultado.value.resultados?.[0]?.valor;

      if (typeof valor !== "number" ||
          !Number.isFinite(valor)) return [];

      return [{
        etiqueta: items[indice].nombre,
        valor,
        texto: `${numero(valor)} %`
      }];
    });

    if (!filas.length) return null;

    return grafica(
      "Condiciones sociales municipales",
      "EIC 2025 · Porcentajes con denominadores propios",
      filas,
      100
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
      const respuesta = await fetch(
        "/api/catalogo/indicadores",
        { cache: "no-store" }
      );

      if (!respuesta.ok) {
        throw new Error(`HTTP ${respuesta.status}`);
      }

      const datos = await respuesta.json();

      const tareas = configuracion.map(config =>
        config.tipo === "territorial"
          ? cargarTerritorial(config, datos.indicadores || [])
          : cargarMunicipal(config, datos.indicadores || [])
      );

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
  void cargar();
});
