"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const zip = document.getElementById("censoZip");
  const csv = document.getElementById("archivoCenso");
  const opcionZip = document.getElementById("censoOpcionZip");
  const opcionCsv = document.getElementById("censoOpcionCsv");
  const limpiar = document.getElementById("censoLimpiarSeleccion");

  if (!zip || !csv || !opcionZip || !opcionCsv) return;

  // datos.js continúa leyendo archivoCenso.
  // Este marcador diferencia un ZIP seleccionado del CSV.
  let zipSeleccionado = false;

  function actualizar() {
    const hayZip = zip.files.length > 0;
    const hayCsv = !zipSeleccionado && csv.files.length > 0;

    zip.disabled = hayCsv;
    csv.disabled = hayZip;

    opcionZip.classList.toggle(
      "gs-carga-opcion--inactiva", hayCsv
    );
    opcionCsv.classList.toggle(
      "gs-carga-opcion--inactiva", hayZip
    );
  }

  zip.addEventListener("change", () => {
    if (zip.files.length) {
      const transferencia = new DataTransfer();
      transferencia.items.add(zip.files[0]);
      csv.files = transferencia.files;
      zipSeleccionado = true;
    } else if (zipSeleccionado) {
      csv.value = "";
      zipSeleccionado = false;
    }
    actualizar();
  });

  csv.addEventListener("change", () => {
    if (!zip.files.length) zipSeleccionado = false;
    actualizar();
  });

  limpiar?.addEventListener("click", () => {
    zip.value = "";
    csv.value = "";
    zipSeleccionado = false;
    actualizar();
  });

  actualizar();
});
