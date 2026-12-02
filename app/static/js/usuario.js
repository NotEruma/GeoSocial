"use strict";
(() => {
  function iniciar() {
    const root = document.getElementById("gsUsuario");
    if (!root) return;
    const token = () => window.GeoSocialSesion?.token?.();
    const elem = (tag, cls, txt) => {
      const n = document.createElement(tag);
      if (cls) n.className = cls;
      if (txt !== undefined) n.textContent = String(txt);
      return n;
    };
    const icono = (nombre) => {
      const n = document.createElement("i");
      n.setAttribute("data-lucide", nombre);
      return n;
    };
    const refrescarIconos = () => window.lucide?.createIcons?.({ nodes: [root] });
    let usuario = null;
    let revision = 0;
    let modalAbierto = null;
    const nombreRol = r => ({ administrador: "Administrador", usuario: "Usuario", invitado: "Invitado" })[r] || "Sin especificar";
    const fecha = v => {
      if (!v) return "No disponible";
      const d = new Date(v);
      return Number.isNaN(d.getTime()) ? "No disponible" : d.toLocaleDateString("es-MX", { day:"numeric", month:"long", year:"numeric" });
    };
    async function request(url, method="GET", body=null) {
      const t = token();
      if (!t) throw new Error("Debes iniciar sesión para realizar esta operación.");
      const r = await fetch(url, { method, cache:"no-store", headers:{
        Authorization:`Bearer ${t}`, ...(body ? {"Content-Type":"application/json"} : {})
      }, ...(body ? { body: JSON.stringify(body) } : {}) });
      const data = await r.json().catch(() => null);
      if (!r.ok) {
        const detail = data?.detail;
        throw new Error(typeof detail === "string" ? detail : `Error HTTP ${r.status}`);
      }
      return data;
    }
    function itemInfo(label, value, css="") {
      const div = elem("div", "gs-profile-stat " + css);
      div.append(elem("span", "gs-profile-stat-label", label), elem("strong", "gs-profile-stat-value", value));
      return div;
    }
    function campo(label, type, value, name) {
      const wrap = elem("label", "gs-profile-field");
      wrap.append(elem("span", null, label));
      const input = document.createElement("input");
      input.type = type; input.name = name; input.value = value || "";
      input.required = name === "nombre";
      if (type === "password") input.autocomplete = name === "actual" ? "current-password" : "new-password";
      if (type === "email") input.autocomplete = "email";
      wrap.append(input);
      return wrap;
    }
    function mensaje(form) { const p = elem("p", "gs-profile-message"); p.setAttribute("role","status"); form.append(p); return p; }
    function formularioEditar(card) {
      const form = elem("form", "gs-profile-form");
      form.append(elem("h3", null, "Editar mi perfil"));
      const nombre = campo(
          "Nombre de usuario",
          "text",
          usuario.nombre,
          "nombre"
      );

      const email = campo(
          "Correo electrónico (opcional)",
          "email",
          usuario.email,
          "email"
      );
      const actual = campo("Contraseña actual (solo para cambiar correo)", "password", "", "actual");
      actual.querySelector("input").required = false;
      form.append(nombre, email, actual);
      const acciones = elem("div", "gs-profile-form-actions");
      const guardar = elem("button", "gs-profile-btn gs-profile-btn-primary", "Guardar cambios"); guardar.type="submit";
      const cancelar = elem("button", "gs-profile-btn gs-profile-btn-neutral", "Cancelar"); cancelar.type="button";
      cancelar.addEventListener("click", cerrarModal);
      acciones.append(guardar, cancelar); form.append(acciones);
      const aviso = mensaje(form);
      form.addEventListener("submit", async ev => {
        ev.preventDefault();
        guardar.disabled = true; aviso.textContent="Guardando cambios...";
        try {
          usuario = await request("/api/mi-perfil", "PATCH", {
            nombre: nombre.querySelector("input").value.trim(),
            email: email.querySelector("input").value.trim() || null,
            password_actual: actual.querySelector("input").value
          });
          cerrarModal();
          render("Tus datos se actualizaron correctamente.");
        } catch (e) { aviso.textContent=e.message; guardar.disabled=false; }
      });
      card.append(form);
    }
    function formularioClave(card) {
      const form = elem("form", "gs-profile-form");
      form.append(elem("h3", null, "Cambiar contraseña"));
      const actual = campo("Contraseña actual", "password", "", "actual");
      const nueva = campo("Nueva contraseña (mínimo 12 caracteres)", "password", "", "nueva");
      nueva.querySelector("input").minLength=12;
      const repetir = campo("Confirmar nueva contraseña", "password", "", "repetir");
      repetir.querySelector("input").minLength=12;
      form.append(actual,nueva,repetir);
      const acciones = elem("div", "gs-profile-form-actions");
      const guardar = elem("button", "gs-profile-btn gs-profile-btn-primary", "Actualizar contraseña"); guardar.type="submit";
      const cancelar = elem("button", "gs-profile-btn gs-profile-btn-neutral", "Cancelar"); cancelar.type="button";
      cancelar.addEventListener("click", cerrarModal);
      acciones.append(guardar,cancelar); form.append(acciones);
      const aviso = mensaje(form);
      form.addEventListener("submit", async ev => {
        ev.preventDefault();
        const p = nueva.querySelector("input").value;
        if (p !== repetir.querySelector("input").value) {aviso.textContent="Las contraseñas nuevas no coinciden.";return;}
        if (p.length < 12) {aviso.textContent="La nueva contraseña debe tener al menos 12 caracteres.";return;}
        guardar.disabled=true; aviso.textContent="Actualizando contraseña...";
        try {
          await request("/api/mi-perfil/clave", "PATCH", {password_actual:actual.querySelector("input").value,password_nueva:p});
          cerrarModal();

        if (usuario) {
          usuario.debe_cambiar_password = false;
        }

        render("Contraseña actualizada correctamente.");
        } catch(e) { aviso.textContent=e.message; guardar.disabled=false; }
      });
      card.append(form);
    }
    function cerrarModal() {
      if (!modalAbierto) return;
      const { fondo, previo, onTecla } = modalAbierto;
      document.removeEventListener("keydown", onTecla);
      fondo.remove();
      document.body.classList.remove("gs-profile-modal-open");
      modalAbierto = null;
      if (previo?.isConnected) previo.focus();
    }
    function abrirModal(titulo, construirFormulario) {
      cerrarModal();
      const previo = document.activeElement;
      const fondo = elem("div", "gs-profile-modal-backdrop");
      const dialogo = elem("section", "gs-profile-modal-dialog");
      dialogo.setAttribute("role", "dialog");
      dialogo.setAttribute("aria-modal", "true");
      dialogo.setAttribute("aria-labelledby", "gsProfileModalTitle");
      const encabezado = elem("div", "gs-profile-modal-header");
      const h = elem("h2", null, titulo);
      h.id = "gsProfileModalTitle";
      const cerrar = elem("button", "gs-profile-modal-close", "×");
      cerrar.type="button";
      cerrar.setAttribute("aria-label", "Cerrar ventana");
      cerrar.addEventListener("click", cerrarModal);
      encabezado.append(h, cerrar);
      dialogo.append(encabezado);
      // Reutiliza las mismas validaciones y peticiones PATCH ya implementadas.
      construirFormulario(dialogo);
      fondo.append(dialogo);
      fondo.addEventListener("mousedown", e => {
        if (e.target === fondo) cerrarModal();
      });
      const onTecla = e => {
        if (e.key === "Escape") { e.preventDefault(); cerrarModal(); return; }
        if (e.key !== "Tab") return;
        const controles = [...dialogo.querySelectorAll(
          'button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), a[href]'
        )].filter(el => el.getClientRects().length > 0);
        if (!controles.length) return;
        const primero=controles[0], ultimo=controles[controles.length-1];
        if (e.shiftKey && document.activeElement===primero) {
          e.preventDefault(); ultimo.focus();
        } else if (!e.shiftKey && document.activeElement===ultimo) {
          e.preventDefault(); primero.focus();
        }
      };
      document.body.append(fondo);
      document.body.classList.add("gs-profile-modal-open");
      modalAbierto={fondo, previo, onTecla};
      document.addEventListener("keydown",onTecla);
      dialogo.querySelector("input")?.focus();
    }
    function render(exito="") {
      root.replaceChildren();
      root.className="gs-module gs-profile-page";
      const card=elem("article", "gs-profile-card-new");
      const head=elem("div", "gs-profile-heading");
      head.append(elem("h2",null,"Mi perfil"),elem("p",null,"Información de tu cuenta en GeoSocial"));
      card.append(head);
      const avatar=elem("div", "gs-profile-hero-avatar");
      avatar.setAttribute("aria-hidden","true");
      avatar.append(icono(usuario?.rol === "administrador" ? "shield-user" : "user-round"));
      card.append(avatar);
      card.append(elem("h3", "gs-profile-displayname", usuario?.nombre || "Invitado"));
      card.append(elem("p", "gs-profile-email", usuario?.email || "Sin correo registrado"));
      if (usuario) {
        const stats=elem("div", "gs-profile-stats");
        stats.append(itemInfo("Rol",nombreRol(usuario.rol)),itemInfo("Estado",usuario.activo ? "Activo" : "Inactivo", usuario.activo ? "gs-profile-active" : ""),itemInfo("Cuenta creada", fecha(usuario.creado_en)));
        card.append(stats);
        const actions=elem("div", "gs-profile-actions");
        const editar=elem("button", "gs-profile-btn gs-profile-btn-primary", "Editar perfil"); editar.type="button";
        const clave=elem("button", "gs-profile-btn gs-profile-btn-neutral", "Cambiar contraseña"); clave.type="button";
        editar.addEventListener("click", () => abrirModal("Editar perfil", formularioEditar));
        clave.addEventListener("click", () => abrirModal("Cambiar contraseña", formularioClave));
        actions.append(editar,clave); card.append(actions);
      } else card.append(elem("p", "gs-profile-guest", "Puedes explorar la información pública. Inicia sesión para consultar y editar los datos de tu cuenta."));
      const salir=elem("button", "gs-profile-btn gs-profile-btn-logout", usuario ? "Cerrar sesión" : "Cambiar acceso");
      salir.type="button"; salir.addEventListener("click", () => document.getElementById("changeAccessBtn")?.click());
      card.append(salir);
      if(exito) card.append(elem("p","gs-profile-success",exito));
      root.append(card);
      refrescarIconos();
    }
    async function cargar() {
      const n=++revision;
      if (!token()) {cerrarModal();usuario=null;render();return;}
      try {
        const u=await request("/api/mi-perfil");
        if(n!==revision || !token())return;
        usuario = u;
        render();

        if (usuario.debe_cambiar_password) {
          abrirModal(
            "Debes cambiar tu contraseña temporal",
            formularioClave
          );
        }
      } catch(e) {
        if(n!==revision)return;
        root.replaceChildren();
        root.className="gs-module gs-profile-page";
        const aviso=elem("article","gs-profile-card-new");
        aviso.append(elem("h2",null,"No se pudo cargar tu perfil"),elem("p","gs-profile-error",e.message));
        const reintentar=elem("button","gs-profile-btn gs-profile-btn-primary","Reintentar");
        reintentar.type="button";
        reintentar.addEventListener("click",()=>{void cargar();});
        aviso.append(reintentar); root.append(aviso);
      }
    }
    document.addEventListener("geosocial:sesion", () => {cerrarModal(); void cargar();});
    document.querySelector('[data-view="usuario"]')?.addEventListener("click", () => {void cargar();});
    void cargar();
  }
  if(document.readyState === "loading") document.addEventListener("DOMContentLoaded", iniciar, {once:true});
  else iniciar();
})();
