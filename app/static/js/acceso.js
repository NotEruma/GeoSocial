
"use strict";

const GS_TOKEN = "geosocial_access_token";
const GS_MODE = "geosocial_access_mode";

window.GeoSocialSesion = {
  token: () => sessionStorage.getItem(GS_TOKEN),

  salir: () => {
    sessionStorage.removeItem(GS_TOKEN);
    sessionStorage.removeItem(GS_MODE);

    document.dispatchEvent(
      new CustomEvent("geosocial:sesion", {
        detail: {
          modo: "sin_sesion",
          usuario: null
        }
      })
    );
  }
};

document.addEventListener("DOMContentLoaded", () => {
  const overlay = document.getElementById("accessOverlay");
  const form = document.getElementById("loginForm");
  const guest = document.getElementById("guestButton");
  const identifier = document.getElementById("loginIdentifier");
  const password = document.getElementById("loginPassword");

  if (!overlay || !form || !guest || !identifier || !password) {
    console.error(
      "GeoSocial: faltan elementos HTML del modal de acceso."
    );
    return;
  }

  let message = document.getElementById("loginMessage");

  if (!message) {
    message = document.createElement("p");
    message.id = "loginMessage";
    message.className = "gs-login-message";
    message.setAttribute("role", "alert");
    form.append(message);
  }

  message.hidden = true;

  const submit = form.querySelector('button[type="submit"]');

  const notify = (modo, usuario = null) => {
    document.dispatchEvent(
      new CustomEvent("geosocial:sesion", {
        detail: { modo, usuario }
      })
    );
  };

  const open = () => {
    overlay.hidden = false;
  };

  const close = () => {
    overlay.hidden = true;
    message.hidden = true;
    password.value = "";
  };

  const error = text => {
    message.textContent = text;
    message.hidden = false;
  };

  window.GeoSocialSesion.mostrarAcceso = open;

  // Continuar como invitado
  guest.addEventListener("click", () => {
    sessionStorage.removeItem(GS_TOKEN);
    sessionStorage.setItem(GS_MODE, "invitado");

    notify("invitado");
    close();
  });

  // Inicio de sesión
  form.addEventListener("submit", async event => {
    event.preventDefault();
    message.hidden = true;

    const username = identifier.value.trim();

    if (!username || !password.value) {
      return error("Completa ambos campos.");
    }

    // Temporalmente, el backend solo admite correo.
    if (!username.includes("@")) {
      return error(
        "Por ahora el inicio de sesión funciona con correo electrónico."
      );
    }

    submit.disabled = true;

    try {
      const response = await fetch("/api/auth/login", {
        method: "POST",
        headers: {
          "Content-Type": "application/json"
        },
        body: JSON.stringify({
          email: username,
          password: password.value
        })
      });

      if (!response.ok) {
        throw new Error(
          response.status === 401
            ? "Correo o contraseña incorrectos."
            : "No se pudo iniciar sesión. Comprueba la API."
        );
      }

      const data = await response.json();

      if (!data.access_token) {
        throw new Error("La API no devolvió un token.");
      }

      // Comprobar el token y recuperar el perfil
      const verify = await fetch("/api/auth/me", {
        headers: {
          Authorization: `Bearer ${data.access_token}`
        }
      });

      if (!verify.ok) {
        throw new Error("No se pudo verificar la sesión.");
      }

      const user = await verify.json();

      sessionStorage.setItem(
        GS_TOKEN,
        data.access_token
      );

      sessionStorage.setItem(
        GS_MODE,
        "autenticado"
      );

      notify("autenticado", user);
      close();

    } catch (e) {
      error(e.message || "Error de conexión.");

    } finally {
      submit.disabled = false;
    }
  });

  // Restaurar sesión al recargar la página
  (async () => {
    const token = sessionStorage.getItem(GS_TOKEN);

    if (token) {
      try {
        const response = await fetch("/api/auth/me", {
          headers: {
            Authorization: `Bearer ${token}`
          }
        });

        if (response.ok) {
          sessionStorage.setItem(GS_MODE, "autenticado");

          notify(
            "autenticado",
            await response.json()
          );

          close();
          return;
        }

        sessionStorage.removeItem(GS_TOKEN);
        sessionStorage.removeItem(GS_MODE);

      } catch {
        error(
          "No se pudo verificar la sesión. Inténtalo nuevamente."
        );
        open();
        return;
      }
    }

    if (sessionStorage.getItem(GS_MODE) === "invitado") {
      notify("invitado");
      close();
    } else {
      open();
    }
  })();
});

