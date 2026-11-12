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

  async function listar() {
    if (!token()) return;

    void listarEIC2025();

    listado.textContent = "Consultando conjuntos...";
    try {
      const response = await fetch(`${API}/conjuntos`, {headers: autorizado()});
      const conjuntos = await respuestaJSON(response);
      listado.replaceChildren();
      if (!conjuntos.length) {
        listado.textContent = "No hay conjuntos censales importados.";
        return;
      }
      for (const item of conjuntos) {
        const fila = document.createElement("div");
        fila.className = "gs-dataset-row";
        const info = document.createElement("div");
        const titulo = document.createElement("strong");
        titulo.textContent = `${item.nombre} · ${item.anio_referencia}`;
        const detalle = document.createElement("div");
        detalle.textContent = `${item.registros} registros · ${item.nombre_archivo || "sin nombre"}`;
        info.append(titulo, detalle);
        const eliminar = document.createElement("button");
        eliminar.type = "button";
        eliminar.textContent = "Eliminar conjunto";
        eliminar.className = "gs-delete-dataset";
        eliminar.addEventListener("click", async () => {
          if (!confirm(`¿Eliminar SOLO este conjunto y sus ${item.registros} registros?\nSe conservarán las geometrías y el CSV original.`)) return;
          eliminar.disabled = true;
          try {
            const response = await fetch(`${API}/conjuntos/${item.id}?confirmar=true`, {
              method: "DELETE", headers: autorizado()
            });
            const result = await respuestaJSON(response);
            estado.textContent = `Eliminado: ${result.registros_eliminados} registros. Cartografía conservada.`;
            await listar();
          } catch (error) {
            estado.textContent = error.message;
            eliminar.disabled = false;
          }
        });
        fila.append(info, eliminar);
        listado.append(fila);
      }
    } catch (error) {
      listado.textContent = `No se pudo consultar: ${error.message}`;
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
      estado.textContent = `Importación completada: ${data.filas_importadas} registros. ` +
        `Localidades: ${data.niveles.localidad}; AGEB: ${data.niveles.ageb}; manzanas: ${data.niveles.manzana}.`;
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
