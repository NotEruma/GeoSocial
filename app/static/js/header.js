"use strict";

document.addEventListener("geosocial:sesion", (event) => {
    const { modo, usuario } = event.detail;

    const nombre =
        modo === "autenticado"
            ? (usuario?.nombre || "Usuario")
            : "Invitado";

    const correo =
        modo === "autenticado"
            ? (usuario?.email || "Sin correo")
            : "Invitado";

    const nombreHeader = document.getElementById(
        "sessionState"
    );

    const nombreMenu = document.getElementById(
        "userMenuName"
    );

    const correoMenu = document.getElementById(
        "userEmail"
    );

    if (nombreHeader) {
        nombreHeader.textContent = nombre;
    }

    if (nombreMenu) {
        nombreMenu.textContent = nombre;
    }

    if (correoMenu) {
        correoMenu.textContent = correo;
    }
});

document.addEventListener("DOMContentLoaded", () => {
    const button = document.getElementById(
        "userMenuButton"
    );

    const menu = document.getElementById(
        "userMenu"
    );

    const logout = document.getElementById(
        "changeAccessBtn"
    );

    if (!button || !menu || !logout) {
        console.error(
            "GeoSocial: faltan elementos del menú de usuario"
        );
        return;
    }

    function cerrarMenu() {
        menu.hidden = true;
        button.setAttribute("aria-expanded", "false");
    }

    function alternarMenu() {
        const abrir = menu.hidden;

        menu.hidden = !abrir;
        button.setAttribute(
            "aria-expanded",
            String(abrir)
        );
    }

    button.addEventListener("click", (event) => {
        event.stopPropagation();
        alternarMenu();
    });

    document.addEventListener("click", (event) => {
        if (!menu.contains(event.target)) {
            cerrarMenu();
        }
    });

    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape") {
            cerrarMenu();
            button.focus();
        }
    });

    logout.addEventListener("click", () => {
        cerrarMenu();

        window.GeoSocialSesion?.salir();
        window.GeoSocialSesion?.mostrarAcceso?.();
    });
});
