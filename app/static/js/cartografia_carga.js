"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const selector = document.getElementById("cartografiaZip");
  const boton = document.getElementById("cartografiaImportBtn");
  const estado = document.getElementById("cartografiaImportState");
  const lista = document.getElementById("listaCartografias");
  const actualizarLista = document.getElementById("actualizarCartografias");
  if (!selector || !boton || !estado) return;
  
  async function listarCartografias() {
    if (!lista) return;

    const token = window.GeoSocialSesion?.token();

    if (!token) {
      lista.textContent = "Inicia sesión para consultar la cartografía.";
      return;
    }

    lista.textContent = "Consultando cartografía...";

    try {
      const respuesta = await fetch(
        "/api/admin/datos/cartografia",
        {
          headers: {
            Authorization: `Bearer ${token}`
          },
          cache: "no-store"
        }
      );

      const datos = await respuesta.json().catch(() => []);

      if (!respuesta.ok) {
        throw new Error(
          typeof datos.detail === "string"
            ? datos.detail
            : `HTTP ${respuesta.status}`
        );
      }

      lista.replaceChildren();

      if (!Array.isArray(datos) || datos.length === 0) {
        lista.textContent = "No hay conjuntos cartográficos registrados.";
        return;
      }

      for (const item of datos) {
        const fila = document.createElement("div");
        fila.className = "gs-dataset-row";

        const info = document.createElement("div");

        const titulo = document.createElement("strong");
        titulo.textContent = item.nombre;

        const detalle = document.createElement("p");
        detalle.className = "muted";

        const fecha = item.fecha_carga
          ? new Date(item.fecha_carga).toLocaleString("es-MX")
          : "Fecha no disponible";

        detalle.textContent =
          `${item.fuente} · Marco ${item.anio_marco} · ` +
          `${item.total_ageb} AGEB · ` +
          `${item.total_manzanas} manzanas`;

        const archivo = document.createElement("small");
        archivo.textContent =
          `${item.archivo_original || "Archivo no especificado"} · ` +
          `EPSG:${item.srid_destino} · ${fecha}`;

        info.append(titulo, detalle, archivo);

        const eliminar = document.createElement("button");
        eliminar.type = "button";
        eliminar.className = "gs-delete-dataset";
        eliminar.textContent = "Eliminar cartografía";

        eliminar.addEventListener("click", async () => {
          if (!confirm(
            `¿Eliminar ${item.nombre}?\n\n` +
            "Se eliminarán sus geometrías actuales de PostGIS. " +
            "Los datos censales y el archivo original no se eliminarán."
          )) return;

          eliminar.disabled = true;

          try {
            const respuesta = await fetch(
              `/api/admin/datos/cartografia/${item.id}?confirmar=true`,
              {
                method: "DELETE",
                headers: {
                  Authorization: `Bearer ${token}`
                }
              }
            );

            const resultado = await respuesta.json().catch(() => ({}));

            if (!respuesta.ok) {
              throw new Error(
                typeof resultado.detail === "string"
                  ? resultado.detail
                  : `HTTP ${respuesta.status}`
              );
            }

            estado.textContent =
              `Cartografía eliminada. ` +
              `${resultado.geometrias_eliminadas} geometrías retiradas.`;

            document.dispatchEvent(
              new Event("geosocial:datos-actualizados")
            );

            await listarCartografias();

          } catch (error) {
            estado.textContent = error.message;
            eliminar.disabled = false;
          }
        });

        fila.append(info, eliminar);
        lista.append(fila);
      }

    } catch (error) {
      lista.textContent =
        `No se pudo consultar la cartografía: ${error.message}`;
    }
  }

  actualizarLista?.addEventListener(
    "click",
    listarCartografias
  );

  void listarCartografias();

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
      await listarCartografias();
    } catch (error) {
      estado.textContent =
        `No se completó la importación: ${error.message}`;
    } finally {
      boton.disabled = false;
      selector.disabled = false;
    }
  });
});
