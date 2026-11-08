
"use strict";

document.addEventListener("DOMContentLoaded", () => {
  const $ = selector => document.querySelector(selector);

  const adminSection = $("#adminImportSection");
  const sessionState = $("#sessionState");
  const mapNotice = $("#mapnotice");

  // Solicitudes a FastAPI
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

  // Estado de PostgreSQL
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

  // Consultar AGEB, manzanas e indicadores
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

  // Botones de consultas
  $("#healthBtn").addEventListener("click", salud);
  $("#queryBtn").addEventListener("click", consulta);

  // Cambiar entre sesión autenticada e invitado
  $("#changeAccessBtn").addEventListener("click", () => {
    window.GeoSocialSesion?.salir();
    window.GeoSocialSesion?.mostrarAcceso?.();
  });

  // Actualizar interfaz según el rol
  document.addEventListener("geosocial:sesion", event => {
    const { modo, usuario } = event.detail;

    const admin =
      modo === "autenticado" &&
      usuario?.rol === "administrador";

    adminSection.hidden = !admin;

    sessionState.textContent =
      modo === "autenticado"
        ? `${usuario.nombre} · ${usuario.rol}`
        : modo === "invitado"
          ? "Acceso como invitado"
          : "Sin sesión";
  });

  // Importación exclusiva del administrador
  $("#importBtn").addEventListener("click", async () => {
    const token = window.GeoSocialSesion?.token();

    if (!token) return;

    if (!confirm(
      "¿Confirmas actualizar los datos censales de 2020?"
    )) {
      return;
    }

    const button = $("#importBtn");
    button.disabled = true;

    $("#importState").textContent = "Importando…";

    try {
      const result = await get(
        "/api/admin/importar-inegi",
        {
          method: "POST",
          headers: {
            "Content-Type": "application/json",
            Authorization: `Bearer ${token}`
          },
          body: JSON.stringify({
            confirmar: true
          })
        }
      );

      $("#importState").textContent = result.mensaje;
      $("#importState").className = "ok";

      await salud();
      await consulta();

    } catch (e) {
      $("#importState").textContent = e.message;
      $("#importState").className = "err";

    } finally {
      button.disabled = false;
    }
  });

  // Inicializar el panel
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
