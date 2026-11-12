"use strict";

// Script autónomo para insertar luego de datos.js (no reemplaza nada de Censo 2020).
document.addEventListener("DOMContentLoaded", () => {
  const lista = document.getElementById("listaConjuntos");
  const token = () => window.GeoSocialSesion?.token();
  if (!lista) return;

  const bloque = document.createElement("section");
  bloque.className = "gs-eic2025-carga";
  const titulo = document.createElement("h3");
  titulo.textContent = "Actualizar Encuesta Intercensal 2025";
  const texto = document.createElement("p");
  texto.textContent = "Selecciona los dos CSV originales de Veracruz. Se actualizarán únicamente los 12 indicadores municipales preliminares; no se almacenan microdatos.";

  const etiquetaV = document.createElement("label");
  etiquetaV.textContent = "Viviendas.csv";
  const viviendas = document.createElement("input");
  viviendas.type = "file";
  viviendas.accept = ".csv,text/csv";
  const etiquetaP = document.createElement("label");
  etiquetaP.textContent = "Personas.csv";
  const personas = document.createElement("input");
  personas.type = "file";
  personas.accept = ".csv,text/csv";
  const boton = document.createElement("button");
  boton.type = "button";
  boton.textContent = "Procesar y actualizar EIC 2025";
  const estado = document.createElement("p");
  estado.setAttribute("role", "status");
  etiquetaV.append(viviendas);
  etiquetaP.append(personas);
  bloque.append(titulo, texto, etiquetaV, etiquetaP, boton, estado);
  // Insertar después del listado de conjuntos censales, sin tocar sus botones.
  lista.insertAdjacentElement("afterend", bloque);

  boton.addEventListener("click", async () => {
    const archivoV = viviendas.files?.[0];
    const archivoP = personas.files?.[0];
    if (!archivoV || !archivoP) {
      estado.textContent = "Selecciona ambos archivos: Viviendas.csv y Personas.csv.";
      return;
    }
    const jwt = token();
    if (!jwt) {
      estado.textContent = "Inicia sesión con permisos de importación.";
      return;
    }
    if (!confirm("¿Actualizar los 12 indicadores preliminares de EIC 2025 para Coatzacoalcos? Censo 2020 no se modificará.")) return;
    const form = new FormData();
    form.append("viviendas", archivoV);
    form.append("personas", archivoP);
    form.append("confirmar", "true");
    boton.disabled = true;
    estado.textContent = "Subiendo y procesando ambos archivos…";
    try {
      const respuesta = await fetch("/api/admin/datos/eic-2025", {
        method: "POST",
        headers: { Authorization: `Bearer ${jwt}` },
        body: form,
      });
      const datos = await respuesta.json().catch(() => ({}));
      if (!respuesta.ok) {
        throw new Error(typeof datos.detail === "string" ? datos.detail : `HTTP ${respuesta.status}`);
      }
      estado.textContent = `Actualizados ${datos.indicadores_actualizados} indicadores (${datos.estado}). Abre o actualiza Datos para ver el resumen.`;
    } catch (error) {
      estado.textContent = `No se actualizaron los indicadores: ${error.message}`;
    } finally {
      boton.disabled = false;
    }
  });
});
