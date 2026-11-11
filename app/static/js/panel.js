"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const $ = selector => document.querySelector(selector);

  const adminSection = $("#adminImportSection");
  const mapNotice = $("#mapnotice");
  const get = async (url, options) => {
    const response = await fetch(url, options);
    const body = await response.json();

    if (!response.ok) {
      const detail = body.detail;

      throw new Error(
        typeof detail === "string"
          ? detail
          : `HTTP ${response.status}`
      );
    }

    return body;
  };

  async function salud() {
    try {
      const data = await get("/api/salud");

      $("#health").textContent =
        `Conectado: ${data.base ?? data.base_datos ?? "PostgreSQL"}`
        + ` | usuario: ${data.usuario ?? "—"}`;

      $("#health").className = "ok";

      $("#stats").replaceChildren();

      const values = [
        [data.registros_censales, "Registros censales"],
        [data.geometrias_cargadas, "Polígonos"]
      ];

      for (const [count, label] of values) {
        if (count == null) continue;

        const card = document.createElement("div");
        card.className = "card";

        const bold = document.createElement("b");
        bold.textContent = count;

        card.append(
          bold,
          document.createTextNode(label)
        );

        $("#stats").append(card);
      }

      if (
        mapNotice &&
        data.geometrias_cargadas != null
      ) {
        mapNotice.textContent = data.geometrias_cargadas
          ? "PostGIS contiene geometrías; visualízalas en el mapa superior."
          : "Todavía faltan geometrías en PostGIS.";
      }

    } catch (e) {
      $("#health").textContent = e.message;
      $("#health").className = "err";
    }
  }

  async function consulta() {
    const params = new URLSearchParams({
      nivel: $("#nivel").value,
      indicador: $("#indicador").value,
      anio: $("#anio").value,
      limit: "100"
    });

    try {
      const data = await get(
        `/api/territorios?${params}`
      );

      $("#queryStatus").textContent =
        `${data.datos.length} filas visibles (máximo 100)`;

      $("#rows").replaceChildren(
        ...data.datos.map(item => {
          const row = document.createElement("tr");

          [
            item.cvegeo,
            item.tipo,
            item.valor ?? "—",
            item.marca ?? "",
            item.tiene_geometria ? "Sí" : "No"
          ].forEach(value => {
            const cell = document.createElement("td");

            cell.textContent = String(value);
            row.append(cell);
          });

          return row;
        })
      );

    } catch (e) {
      $("#queryStatus").textContent = e.message;
      $("#queryStatus").className = "err";
    }
  }

  $("#healthBtn").addEventListener("click", salud);
  $("#queryBtn").addEventListener("click", consulta);

  document.addEventListener("geosocial:sesion", event => {
    const { modo, usuario } = event.detail;

    const admin =
      modo === "autenticado" &&
      usuario?.rol === "administrador";

    adminSection.hidden = !admin;
  });

  (async () => {
    try {
      const indicators = await get("/api/indicadores");

      $("#indicador").replaceChildren(
        ...indicators.map(entry => {
          const option = document.createElement("option");

          option.value = entry.codigo;
          option.textContent =
            `${entry.nombre} (${entry.codigo})`;

          return option;
        })
      );

      await salud();
      await consulta();

    } catch (e) {
      $("#queryStatus").textContent = e.message;
    }
  })();
});
