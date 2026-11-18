"use strict";

document.addEventListener("DOMContentLoaded", () => {
    const botones = document.querySelectorAll(
        ".gs-nav-item[data-view]"
    );

    const paneles = document.querySelectorAll(
        ".gs-view[data-panel]"
    );

    let esAdministrador = false;

    const ordenModulos = [...botones].map(
    boton => boton.dataset.view
    );

    let vistaAnterior = null;
    let animacionVista = null;

    function animarEntrada(nombre) {
    const panel = [...paneles].find(
        p => p.dataset.panel === nombre
    );

    if (!panel || !vistaAnterior || vistaAnterior === nombre) {
        vistaAnterior = nombre;
        return;
    }

    const anterior = ordenModulos.indexOf(vistaAnterior);
    const siguiente = ordenModulos.indexOf(nombre);

    const direccion = siguiente >= anterior ? 1 : -1;

    vistaAnterior = nombre;

    const reducirMovimiento = window.matchMedia(
        "(prefers-reduced-motion: reduce)"
    ).matches;

    if (reducirMovimiento || !panel.animate) return;

    animacionVista?.cancel();

    animacionVista = panel.animate(
        [
        {
            opacity: .65,
            transform: `translateX(${direccion * 28}px)`
        },
        {
            opacity: 1,
            transform: "translateX(0)"
        }
        ],
        {
        duration: 260,
        easing: "cubic-bezier(.22,.61,.36,1)"
        }
    );
    }

    function abrirSeccion(nombre, zona = null) {
        if (
            (nombre === "carga" || nombre === "gestion") &&
            !esAdministrador
        ) {
            nombre = "mapa";
        }

        for (const panel of paneles) {
            panel.hidden = panel.dataset.panel !== nombre;
        }

        for (const boton of botones) {
            const activo = boton.dataset.view === nombre;

            boton.classList.toggle("active", activo);

            if (activo) {
                boton.setAttribute("aria-current", "page");
            } else {
                boton.removeAttribute("aria-current");
            }
        }

        animarEntrada(nombre);

        if (nombre === "mapa") {
            requestAnimationFrame(() => {
                document.dispatchEvent(
                    new Event("geosocial:mapa-visible")
                );
                if (zona) {
                    document.dispatchEvent(new CustomEvent(
                        "geosocial:localizar-zona",
                        { detail: zona }
                    ));
                }
            });
        }
    }

    // Permite abrir el mapa desde cualquier CVEGEO del Dashboard.
    document.addEventListener("geosocial:ir-zona", evento => {
        const zona = evento.detail;
        if (!zona || !["ageb", "manzana"].includes(zona.nivel)) return;
        abrirSeccion("mapa", zona);
    });

    for (const boton of botones) {
        boton.addEventListener("click", () => {
            abrirSeccion(boton.dataset.view);
        });
    }

    document.addEventListener("geosocial:sesion", event => {
        const { modo, usuario } = event.detail;

        esAdministrador =
            modo === "autenticado" &&
            usuario?.rol === "administrador";

        document.querySelectorAll(
            "[data-admin-only]"
        ).forEach(elemento => {
            elemento.hidden = !esAdministrador;
        });

        document.getElementById("profileName").textContent =
            modo === "autenticado"
                ? usuario.nombre
                : "Invitado";

        document.getElementById("profileEmail").textContent =
            modo === "autenticado"
                ? usuario.email
                : "Invitado";

        document.getElementById("profileRole").textContent =
            modo === "autenticado"
                ? usuario.rol
                : "Acceso como invitado";

        const panelActual = document.querySelector(
            ".gs-view:not([hidden])"
        );

        if (
            !esAdministrador &&
            ["carga", "gestion"].includes(
                panelActual?.dataset.panel
            )
        ) {
            abrirSeccion("mapa");
        }
    });

    abrirSeccion("mapa");
});