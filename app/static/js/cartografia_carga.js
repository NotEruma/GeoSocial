"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const selector = document.getElementById("cartografiaZip");
  const boton = document.getElementById("cartografiaImportBtn");
  const estado = document.getElementById("cartografiaImportState");

  if (!selector || !boton || !estado) return;

  boton.addEventListener("click", async () => {
    const archivo = selector.files?.[0];

    if (!archivo) {
      estado.textContent = "Selecciona el ZIP de cartografía.";
      return;
    }

    if (!archivo.name.toLowerCase().endsWith(".zip")) {
      estado.textContent = "El archivo debe estar en formato ZIP.";
      return;
    }

    const token = window.GeoSocialSesion?.token();

    if (!token) {
      estado.textContent = "Inicia sesión como administrador.";
      return;
    }

    const mensaje =
      "¿Actualizar las geometrías AGEB y manzana de " +
      "Coatzacoalcos? Los datos censales se conservarán.";

    if (!confirm(mensaje)) return;

    const form = new FormData();
    form.append("archivo", archivo);
    form.append("confirmar", "true");

    boton.disabled = true;
    selector.disabled = true;
    estado.textContent =
      "Subiendo y procesando cartografía. " +
      "No cierres esta página durante la importación.";

    try {
      const respuesta = await fetch(
        "/api/admin/datos/cartografia-2020",
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${token}`
          },
          body: form
        }
      );

      const datos = await respuesta.json().catch(() => ({}));

      if (!respuesta.ok) {
        throw new Error(
          typeof datos.detail === "string"
            ? datos.detail
            : `HTTP ${respuesta.status}`
        );
      }

      const ageb = datos.ageb?.importados ?? 0;
      const manzanas = datos.manzana?.importados ?? 0;

      estado.textContent =
        `Cartografía actualizada correctamente. ` +
        `${ageb} AGEB y ${manzanas} manzanas. ` +
        `Total: ${datos.total_actualizados} geometrías.`;

      document.dispatchEvent(
        new Event("geosocial:datos-actualizados")
      );

    } catch (error) {
      estado.textContent =
        `No se completó la importación: ${error.message}`;
    } finally {
      boton.disabled = false;
      selector.disabled = false;
    }
  });
});
