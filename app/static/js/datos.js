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

  async function listar() {
    if (!token()) return;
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
