"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const archivo = document.getElementById("archivoCenso");
  const cargar = document.getElementById("importBtn");
  const estado = document.getElementById("importState");
  const listado = document.getElementById("listaConjuntos");
  const actualizar = document.getElementById("actualizarConjuntos");
  if (!archivo || !cargar || !estado || !listado || !actualizar) return;

  const API = "/api/admin/datos";
  const token = () => window.GeoSocialSesion?.token();
  const autorizado = () => ({Authorization: `Bearer ${token()}`});

  async function respuestaJSON(response) {
    let body = null;
    try { body = await response.json(); } catch { /* respuesta no JSON */ }
    if (!response.ok) {
      const detalle = body?.detail;
      throw new Error(typeof detalle === "string" ? detalle : `HTTP ${response.status}`);
    }
    return body;
  }

  let seccionEIC = null;

  async function listarEIC2025() {
    if (!token()) return;
    if (!seccionEIC) {
      seccionEIC = document.createElement("section");
      seccionEIC.className = "gs-eic2025-section";
      listado.insertAdjacentElement("afterend", seccionEIC);
    }

    seccionEIC.replaceChildren();

    const encabezado = document.createElement("h3");
    encabezado.textContent = "Encuesta Intercensal 2025";

    const descripcion = document.createElement("p");
    descripcion.textContent =
      "Indicadores municipales de Coatzacoalcos (30039).";

    const contenido = document.createElement("div");
    contenido.className = "gs-eic2025-list";
    contenido.textContent = "Consultando indicadores...";

    seccionEIC.append(encabezado, descripcion, contenido);

    try {
      const response = await fetch(
        "/api/encuestas/eic2025/indicadores?cvegeo=30039",
        {
          headers: autorizado(),
          cache: "no-store"
        }
      );

      const data = await respuestaJSON(response);

      if (!Array.isArray(data.indicadores)) {
        throw new Error("Respuesta de indicadores no válida.");
      }

      contenido.replaceChildren();

      const resumen = document.createElement("p");
      resumen.textContent =
        `${data.indicadores.length} indicadores encontrados. ` +
        "Estimaciones preliminares, sin precisión muestral validada.";

      contenido.append(resumen);

      if (!data.indicadores.length) {
        const mensaje = document.createElement("p");
        mensaje.textContent =
          "Todavía no hay indicadores EIC 2025 importados.";
        contenido.append(mensaje);
        return;
      }

      for (const indicador of data.indicadores) {
        const fila = document.createElement("div");
        fila.className = "gs-dataset-row";

        const info = document.createElement("div");

        const titulo = document.createElement("strong");
        titulo.textContent = indicador.nombre_indicador;

        const detalle = document.createElement("div");

        const estado = indicador.estado || "sin estado";
        const grupo = indicador.grupo || "General";

        detalle.textContent =
          `${grupo} · ${estado} · ` +
          `${indicador.registros_validos ?? 0} respuestas válidas`;

        info.append(titulo, detalle);

        const valor = document.createElement("strong");

        const porcentaje = Number(indicador.porcentaje);

        valor.textContent =
          indicador.porcentaje === null ||
          indicador.porcentaje === undefined ||
          !Number.isFinite(porcentaje)
            ? "Sin dato"
            : `${porcentaje.toLocaleString("es-MX", {
                minimumFractionDigits: 2,
                maximumFractionDigits: 4
              })} %`;

        fila.append(info, valor);
        contenido.append(fila);
      }

      const aviso = document.createElement("p");
      aviso.className = "gs-eic2025-aviso";
      aviso.textContent =
        data.aviso ||
        "Datos preliminares de la Encuesta Intercensal 2025.";

      contenido.append(aviso);

    } catch (error) {
      contenido.textContent =
        `No se pudieron consultar los indicadores: ${error.message}`;
    }
  }
  
document.addEventListener(
  "geosocial:datos-actualizados",
  () => {
    void listar();
  }
);

async function listar() {
  if (!token()) return;

  listado.textContent = "Consultando conjuntos de datos...";

  const filas = document.createDocumentFragment();

  try {
    // Censo 2020: conjuntos registrados.
    const response = await fetch(
      `${API}/conjuntos`,
      { headers: autorizado(), cache: "no-store" }
    );

    const conjuntos = await respuestaJSON(response);

    for (const item of conjuntos) {
      const fila = document.createElement("div");
      fila.className = "gs-dataset-row";

      const info = document.createElement("div");

      const titulo = document.createElement("strong");
      titulo.textContent =
        `${item.nombre} · ${item.anio_referencia}`;

      const detalle = document.createElement("p");
      detalle.className = "muted";
      detalle.textContent =
        `${item.registros} registros · ` +
        `${item.nombre_archivo || "Archivo no especificado"}`;

      info.append(titulo, detalle);

      const eliminar = document.createElement("button");
      eliminar.type = "button";
      eliminar.textContent = "Eliminar conjunto";
      eliminar.className = "gs-delete-dataset";

      eliminar.addEventListener("click", async () => {
        if (!confirm(
          `¿Eliminar SOLO este conjunto y sus ` +
          `${item.registros} registros?\n` +
          `Se conservarán las geometrías.`
        )) return;

        eliminar.disabled = true;

        try {
          const respuesta = await fetch(
            `${API}/conjuntos/${item.id}?confirmar=true`,
            {
              method: "DELETE",
              headers: autorizado()
            }
          );

          const resultado = await respuestaJSON(respuesta);

          estado.textContent =
            `Eliminados ${resultado.registros_eliminados} registros.`;
            document.dispatchEvent(
              new Event("geosocial:datos-actualizados")
            );
          await listar();

        } catch (error) {
          estado.textContent = error.message;
          eliminar.disabled = false;
        }
      });

      fila.append(info, eliminar);
      filas.append(fila);
    }

  } catch (error) {
    const aviso = document.createElement("p");
    aviso.className = "err";
    aviso.textContent =
      `No se pudo consultar el Censo 2020: ${error.message}`;

    filas.append(aviso);
  }

  try {
    const response = await fetch(
      "/api/encuestas/eic2025/indicadores?cvegeo=30039",
      {
        headers: autorizado(),
        cache: "no-store"
      }
    );

    const datos = await respuestaJSON(response);
    const indicadores = datos.indicadores || [];

    if (indicadores.length > 0) {
      const fila = document.createElement("div");
      fila.className = "gs-dataset-row gs-dataset-eic";

      const info = document.createElement("div");

      const titulo = document.createElement("strong");
      titulo.textContent = "Encuesta Intercensal · 2025";

      const detalle = document.createElement("p");
      detalle.className = "muted";
      detalle.textContent =
        `${indicadores.length} indicadores municipales · ` +
        `Coatzacoalcos (30039)`;

      const aviso = document.createElement("small");
      aviso.className = "gs-dataset-note";
      aviso.textContent =
        "Resultados preliminares. No representan AGEB ni manzanas.";

      info.append(titulo, detalle, aviso);

      const eliminarEIC = document.createElement("button");
      eliminarEIC.type = "button";
      eliminarEIC.textContent = "Eliminar EIC 2025";
      eliminarEIC.className = "gs-delete-dataset";

      eliminarEIC.addEventListener("click", async () => {
        if (!confirm(
          "¿Eliminar todos los indicadores de EIC 2025 de Coatzacoalcos (30039)?"
        )) return;

        eliminarEIC.disabled = true;

        try {
          const respuesta = await fetch(
            "/api/admin/datos/eic-2025?confirmar=true",
            {
              method: "DELETE",
              headers: autorizado()
            }
          );

          const resultado = await respuestaJSON(respuesta);

          estado.textContent =
            `${resultado.mensaje} Registros eliminados: ${resultado.registros_eliminados}.`;

          document.dispatchEvent(
            new Event("geosocial:datos-actualizados")
          );

          await listar();

        } catch (error) {
          estado.textContent = error.message;
          eliminarEIC.disabled = false;
        }
      });

      fila.append(info, eliminarEIC);
      filas.append(fila);
    }

  } catch (error) {
    const aviso = document.createElement("p");
    aviso.className = "err";
    aviso.textContent =
      `No se pudo consultar la EIC 2025: ${error.message}`;
    filas.append(aviso);
  }

  listado.replaceChildren();

  if (!filas.childNodes.length) {
    listado.textContent = "No hay conjuntos de datos disponibles.";
  } else {
    listado.append(filas);
  }
}

  cargar.addEventListener("click", async () => {
    const seleccionado = archivo.files?.[0];
    if (!seleccionado) {
      estado.textContent = "Selecciona primero el CSV original de Veracruz.";
      return;
    }
    if (!confirm(`¿Importar el archivo original "${seleccionado.name}"? Se actualizará el conjunto INEGI 2020 existente.`)) return;
    const form = new FormData();
    form.append("archivo", seleccionado);
    form.append("confirmar", "true");
    cargar.disabled = true;
    estado.textContent = "Validando e importando el CSV; no cierres esta pestaña.";
    try {
      const response = await fetch(`${API}/inegi-2020`, {
        method: "POST", headers: autorizado(), body: form
      });
      const data = await respuestaJSON(response);
      estado.textContent =
        `Importación completada: ${data.filas_importadas} registros. ` +
        `Indicadores sincronizados: ${data.catalogo?.indicadores ?? 0}.`;

      document.dispatchEvent(
        new Event("geosocial:datos-actualizados")
      );

      await listar();
    } catch (error) {
      estado.textContent = `No se importó: ${error.message}`;
    } finally {
      cargar.disabled = false;
    }
  });

  actualizar.addEventListener("click", listar);
  document.querySelector('[data-view="carga"]')?.addEventListener("click", () => {
    if (token()) listar();
  });
  document.addEventListener("geosocial:sesion", event => {
    if (event.detail.modo === "autenticado" &&
        event.detail.usuario?.rol === "administrador") listar();
  });
  if (token()) listar();
});
