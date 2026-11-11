"use strict";

document.addEventListener("DOMContentLoaded", () => {
    const mapElement = document.getElementById("geosocialMap");
    const nivelSelect = document.getElementById("mapNivel");
    const indicadorSelect = document.getElementById("mapIndicador");
    const statusElement = document.getElementById("mapStatus");

    if (!mapElement) return;

    const mapa = L.map("geosocialMap").setView(
        [18.145, -94.43],
        12
    );

    document.addEventListener("geosocial:mapa-visible", () => {
        mapa.invalidateSize();
    });

    L.tileLayer(
        "https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png",
        {
            attribution: "&copy; OpenStreetMap contributors",
            maxZoom: 19
        }
    ).addTo(mapa);

    let capaActual = null;
    let solicitudActual = null;
    let nivelAnterior = null;

    function obtenerColor(valor, maximo) {
        if (valor === null || valor === undefined) {
            return "#CBD5E1";
        }

        const proporcion = maximo > 0
            ? Math.min(valor / maximo, 1)
            : 0;

        if (proporcion > 0.8) return "#176E6A";
        if (proporcion > 0.6) return "#238B86";
        if (proporcion > 0.4) return "#2FA8A1";
        if (proporcion > 0.2) return "#5FC7C1";
        return "#C8EEEB";
    }

    async function cargarMapa() {
        const nivel = nivelSelect.value;
        const indicador = indicadorSelect.value;

        if (solicitudActual) {
            solicitudActual.abort();
        }

        solicitudActual = new AbortController();

        statusElement.textContent = "Cargando geometrías...";

        try {
            const params = new URLSearchParams({
                nivel,
                indicador,
                anio: "2020",
                limit: "10000"
            });

            const response = await fetch(
                `/api/mapa?${params}`,
                { signal: solicitudActual.signal }
            );

            if (!response.ok) {
                throw new Error(
                    `Error HTTP ${response.status}`
                );
            }

            const geojson = await response.json();
            const features = geojson.features || [];

            const valores = features
                .map(f => f.properties.valor)
                .filter(v => typeof v === "number");

            const maximo = valores.length
                ? Math.max(...valores)
                : 0;

            if (capaActual) {
                mapa.removeLayer(capaActual);
            }

            capaActual = L.geoJSON(geojson, {
                style: feature => ({
                    color: "#FFFFFF",
                    weight: nivel === "manzana" ? 0.4 : 1,
                    opacity: 0.9,
                    fillColor: obtenerColor(
                        feature.properties.valor,
                        maximo
                    ),
                    fillOpacity: 0.7
                }),

                onEachFeature: (feature, layer) => {
                    const clave = feature.properties.cvegeo;
                    const valor = feature.properties.valor;

                    layer.bindPopup(`
                        <strong>Clave: ${clave}</strong>
                        <p>Indicador: ${indicador}</p>
                        <p>Valor: ${
                            valor === null ? "No disponible" : valor
                        }</p>
                    `);
                }
            }).addTo(mapa);

            if (
                capaActual.getLayers().length > 0 &&
                nivelAnterior !== nivel
            ) {
                mapa.invalidateSize();

                mapa.fitBounds(capaActual.getBounds(), {
                    paddingTopLeft: [30, 80],
                    paddingBottomRight: [30, 100],
                    maxZoom: 13
                });
            }
            nivelAnterior = nivel;

            statusElement.textContent =
                `${features.length} polígonos cargados (${nivel}).`;

        } catch (error) {
            if (error.name === "AbortError") return;

            console.error(error);
            statusElement.textContent =
                "No se pudieron cargar las geometrías.";
        }
    }

    nivelSelect.addEventListener("change", cargarMapa);
    indicadorSelect.addEventListener("change", cargarMapa);

    cargarMapa();
});