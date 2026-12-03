"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const contenedor = document.getElementById("importacionEIC2025");
  const token = () => window.GeoSocialSesion?.token();
  if (!contenedor) return;

  const bloque = document.createElement("section");
  bloque.className = "gs-import-card gs-eic2025-carga";

  bloque.innerHTML = `
    <div class="gs-import-card-head">
      <div>
        <h4>Encuesta Intercensal 2025</h4>
        <p class="muted">
          Carga los archivos originales de Veracruz para actualizar
          los 12 indicadores municipales preliminares utilizados en GeoSocial.
        </p>
      </div>

      <div class="gs-import-badge">
        INEGI · 2025
      </div>
    </div>

    <div class="gs-import-meta">
      <div>
        <span class="gs-import-meta-label">Archivos originales esperados</span>
        <strong>Viviendas.csv y Personas.csv</strong>
      </div>
      <div>
        <span class="gs-import-meta-label">Cobertura utilizada</span>
        <strong>Coatzacoalcos (municipio 30039)</strong>
      </div>
    </div>

    <div class="gs-carga-alternativas" id="eicModalidades">

      <div class="gs-carga-opcion" id="eicOpcionZip">
        <h5>Paquete ZIP original</h5>
        <p class="muted">
          Sube el paquete completo descargado del INEGI.
        </p>
        <small>eic2025_micro_30_csv.zip</small>

        <label for="eicZip">Seleccionar ZIP</label>
        <input id="eicZip" type="file" accept=".zip">
      </div>

      <div class="gs-carga-o" aria-hidden="true">
        <span>o</span>
      </div>

      <div class="gs-carga-opcion" id="eicOpcionCsv">
        <h5>Archivos CSV extraídos</h5>
        <p class="muted">
          Selecciona los dos CSV requeridos.
        </p>

        <div class="gs-carga-csv-doble">
          <div>
            <label for="eicViviendas">Viviendas</label>
            <input
              id="eicViviendas"
              type="file"
              accept=".csv"
            >
            <small>viviendas30.csv</small>
          </div>

          <div>
            <label for="eicPersonas">Personas</label>
            <input
              id="eicPersonas"
              type="file"
              accept=".csv"
            >
            <small>personas30.csv</small>
          </div>
        </div>
      </div>
    </div>

    <button
      id="eicLimpiarSeleccion"
      class="gs-carga-limpiar"
      type="button"
    >
      Cambiar modalidad
    </button>
    <div class="gs-carga-acciones">
  <button
    id="eicProcesarBtn"
    class="btn btn-primary"
    type="button"
  >
    Validar e importar
  </button>
</div>

<p id="eicEstado" class="gs-import-estado" role="status" aria-live="polite"></p>
  `;
 
const archivoZipInput = bloque.querySelector("#eicZip");
const viviendas = bloque.querySelector("#eicViviendas");
const personas = bloque.querySelector("#eicPersonas");
const boton = bloque.querySelector("#eicProcesarBtn");
const estado = bloque.querySelector("#eicEstado");
const opcionZip = bloque.querySelector("#eicOpcionZip");
const opcionCsv = bloque.querySelector("#eicOpcionCsv");
const limpiar = bloque.querySelector("#eicLimpiarSeleccion");

contenedor.replaceChildren(bloque);

function actualizarModalidades() {
  const hayZip = archivoZipInput.files.length > 0;
  const hayCsv =
    viviendas.files.length > 0 ||
    personas.files.length > 0;

  archivoZipInput.disabled = hayCsv;
  viviendas.disabled = hayZip;
  personas.disabled = hayZip;

  opcionZip.classList.toggle(
    "gs-carga-opcion--inactiva", hayCsv
  );
  opcionCsv.classList.toggle(
    "gs-carga-opcion--inactiva", hayZip
  );
}

[archivoZipInput, viviendas, personas].forEach(input => {
  input.addEventListener("change", actualizarModalidades);
});

limpiar.addEventListener("click", () => {
  archivoZipInput.value = "";
  viviendas.value = "";
  personas.value = "";
  estado.textContent = "";
  actualizarModalidades();
});

actualizarModalidades();

  boton.addEventListener("click", async () => {

    const archivoZip = archivoZipInput.files?.[0];
    const archivoV = viviendas.files?.[0];
    const archivoP = personas.files?.[0];

    if (!archivoZip && (!archivoV || !archivoP)) {
      estado.textContent =
        "Selecciona el ZIP original o ambos archivos CSV.";
      return;
    }

    if (archivoZip && (archivoV || archivoP)) {
      estado.textContent =
        "No puedes utilizar ambas modalidades a la vez.";
      return;
    }

    const jwt = token();

    if (!jwt) {
      estado.textContent =
        "Inicia sesión con permisos de importación.";
      return;
    }

    if (!confirm(
      "¿Actualizar los 12 indicadores preliminares " +
      "de EIC 2025 para Coatzacoalcos? " +
      "El Censo 2020 no se modificará."
    )) return;

    const form = new FormData();

    if (archivoZip) {
      form.append("paquete", archivoZip);
    } else {
      form.append("viviendas", archivoV);
      form.append("personas", archivoP);
    }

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
      document.dispatchEvent(new Event("geosocial:datos-actualizados"));
    } catch (error) {
      estado.textContent = `No se actualizaron los indicadores: ${error.message}`;
    } finally {
      boton.disabled = false;
    }
  });
});
