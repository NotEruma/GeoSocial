"use strict";
(() => {
  const inicio = () => {
    if (window.__gsGestionUsuariosInicializado) return;
    window.__gsGestionUsuariosInicializado = true;
    const perfil = null;
    const gestion = document.getElementById("gsGestionUsuarios");
    if (!perfil && !gestion) return;
    const API = "/api/admin/gestion-usuarios";
    const token = () => window.GeoSocialSesion?.token();
    const sesion = { usuario: null };
    let versionGestion = 0;
    const nodo = (tag, texto, clase) => {
      const e = document.createElement(tag);
      if (texto !== undefined) e.textContent = String(texto);
      if (clase) e.className = clase;
      return e;
    };
    const campo = (tipo, placeholder, required = true) => {
      const e = document.createElement("input");
      e.type = tipo; e.placeholder = placeholder; e.required = required;
      e.className = "gs-gu-input";
      return e;
    };
    const boton = (texto, accion) => {
      const b = nodo("button", texto, "gs-gu-btn");
      b.type = "button"; b.addEventListener("click", accion); return b;
    };
    async function request(url, {method="GET", body} = {}) {
      const t = token();
      if (!t) throw new Error("Inicia sesión para continuar");
      const r = await fetch(url, {method, cache:"no-store", headers:{
        "Authorization": `Bearer ${t}`,
        ...(body ? {"Content-Type":"application/json"} : {})
      }, ...(body ? {body:JSON.stringify(body)} : {})});
      let data;
      try { data = await r.json(); } catch { data = null; }
      if (!r.ok) {
        const d = data?.detail;
        throw new Error(typeof d === "string" ? d : `Error HTTP ${r.status}`);
      }
      return data;
    }

    function abrirRegistroUsuario() {
      const modal = document.createElement("dialog");
      modal.className = "gs-gu-modal";

      modal.innerHTML = `
        <form id="gsGuRegistro" class="gs-gu-form">
          <div class="gs-gu-modal-header">
            <div>
              <h2>Nuevo usuario</h2>
              <p>Registra una cuenta para acceder a GeoSocial.</p>
            </div>
            <button type="button" class="gs-gu-close"
                    id="gsGuCerrar" aria-label="Cerrar">×</button>
          </div>

          <label for="gsGuNombre">Nombre de usuario</label>
          <input id="gsGuNombre" type="text"
                maxlength="120" required autocomplete="off">

          <label for="gsGuEmail">Correo electrónico (Opcional)</label>
          <input id="gsGuEmail" type="email"
                maxlength="254" autocomplete="off">

          <label for="gsGuRol">Rol</label>
          <select id="gsGuRol">
            <option value="usuario">Usuario</option>
            <option value="administrador">Administrador</option>
          </select>

          <fieldset class="gs-gu-password-options">
            <legend>Contraseña inicial</legend>

            <label>
              <input type="radio" name="modoPassword"
                    value="generada" checked>
              Generar contraseña temporal segura
            </label>

            <label>
              <input type="radio" name="modoPassword"
                    value="manual">
              Establecer contraseña personalizada
            </label>
          </fieldset>

          <div id="gsGuPasswordManual" hidden>
            <label for="gsGuPassword">Contraseña inicial</label>
            <input id="gsGuPassword" type="password"
                  minlength="12" maxlength="128"
                  autocomplete="new-password">
          </div>

          <p class="gs-gu-hint">
            El usuario deberá cambiar su contraseña
            después de iniciar sesión.
          </p>

          <p class="gs-gu-feedback" role="status"></p>

          <div class="gs-gu-modal-actions">
            <button type="button" class="gs-gu-btn-light"
                    id="gsGuCancelar">Cancelar</button>
            <button type="submit" class="gs-gu-btn-primary"
                    id="gsGuGuardar">Crear usuario</button>
          </div>
        </form>
      `;

      document.body.append(modal);

      const form = modal.querySelector("#gsGuRegistro");
      const manual = modal.querySelector("#gsGuPasswordManual");
      const password = modal.querySelector("#gsGuPassword");
      const mensaje = modal.querySelector(".gs-gu-feedback");
      const guardar = modal.querySelector("#gsGuGuardar");
      const cerrar = () => modal.close();

      modal.querySelector("#gsGuCerrar").onclick = cerrar;
      modal.querySelector("#gsGuCancelar").onclick = cerrar;
      modal.addEventListener("close", () => modal.remove());

      modal.addEventListener("click", e => {
        if (e.target === modal) cerrar();
      });

      form.querySelectorAll('[name="modoPassword"]').forEach(radio => {
        radio.addEventListener("change", () => {
          const personalizado =
            form.querySelector('[name="modoPassword"]:checked').value
            === "manual";

          manual.hidden = !personalizado;
          password.required = personalizado;
          if (!personalizado) password.value = "";
        });
      });

      form.addEventListener("submit", async e => {
        e.preventDefault();
        guardar.disabled = true;
        mensaje.textContent = "Registrando usuario...";

        const modo = form.querySelector(
          '[name="modoPassword"]:checked'
        ).value;

        try {
          const creado = await request(API, {
            method: "POST",
            body: {
              nombre: form.querySelector("#gsGuNombre").value.trim(),
              email: form.querySelector("#gsGuEmail").value.trim() || null,
              rol: form.querySelector("#gsGuRol").value,
              modo_password: modo,
              password: modo === "manual" ? password.value : null
            }
          });

          if (creado.password_temporal) {
            form.replaceChildren();

            const titulo = nodo("h2", "Usuario registrado");
            const aviso = nodo(
              "p",
              "Copia esta contraseña y entrégala al usuario por un medio seguro. No se volverá a mostrar."
            );

            const clave = document.createElement("input");
            clave.type = "text";
            clave.readOnly = true;
            clave.value = creado.password_temporal;
            clave.className = "gs-gu-generated-key";

            const copiar = boton("Copiar contraseña", async () => {
              try {
                await navigator.clipboard.writeText(clave.value);
                copiar.textContent = "Copiada";
              } catch {
                clave.select();
              }
            });

            const terminar = boton("Finalizar", cerrar);
            terminar.classList.add("gs-gu-btn-primary");

            form.append(titulo, aviso, clave, copiar, terminar);
          } else {
            cerrar();
          }

          await pintarGestion();

        } catch (error) {
          mensaje.textContent = error.message;
          guardar.disabled = false;
        }
      });

      modal.showModal();
      modal.querySelector("#gsGuNombre").focus();
    }

    async function pintarPerfil() {
      if (!perfil) return;
      perfil.replaceChildren(nodo("h2", "Mi perfil"));
      if (!token()) { perfil.append(nodo("p", "Inicia sesión para consultar tu perfil.")); return; }
      try {
        const u = await request("/api/mi-perfil");
        for (const [k,v] of [["Nombre de usuario", u.nombre],["Correo", u.email || "Sin correo registrado"],["Rol",u.rol],["Estado",u.activo?"Activo":"Inactivo"]]) {
          perfil.append(nodo("p", `${k}: ${v}`));
        }
        const encabezado = nodo("h3", "Cambiar contraseña");
        const actual = campo("password", "Contraseña actual");
        const nueva = campo("password", "Nueva contraseña (12 caracteres mínimo)");
        actual.autocomplete="current-password"; nueva.autocomplete="new-password";
        const mensaje = nodo("p", "", "gs-gu-msg");
        const guardar = boton("Actualizar contraseña", async () => {
          guardar.disabled=true;
          try {
            const respuesta = await request("/api/mi-perfil/clave", {
              method:"PATCH", body:{password_actual:actual.value,password_nueva:nueva.value}
            });
            mensaje.textContent=respuesta.mensaje;
            actual.value=""; nueva.value="";
          } catch(e) {mensaje.textContent=e.message;}
          finally {guardar.disabled=false;}
        });
        perfil.append(encabezado, actual, nueva, guardar, mensaje);
      } catch(e) { perfil.append(nodo("p", e.message)); }
    }

    async function pintarGestion() {
      if (!gestion) return;
      const versionActual = ++versionGestion;
      gestion.replaceChildren(nodo("h2", "Gestión de usuarios"));
      const mensaje = nodo("p", "", "gs-gu-msg");
      gestion.append(mensaje);
      if (!token()) { mensaje.textContent="Inicia sesión como administrador."; return; }
      let usuarios;

      try {
        usuarios = await request(API);
      } catch (e) {
        if (versionActual === versionGestion) {
          mensaje.textContent = e.message;
        }
        return;
      }

      if (versionActual !== versionGestion) return;

      const cabecera = nodo("div", undefined, "gs-gu-toolbar");

      const descripcion = nodo("div");
      descripcion.append(
        nodo("h3", "Administración de cuentas"),
        nodo("p", "Consulta y administra los usuarios de GeoSocial.")
      );

      const nuevo = boton("＋ Nuevo usuario", abrirRegistroUsuario);
      nuevo.classList.add("gs-gu-btn-primary");

      cabecera.append(descripcion, nuevo);
      gestion.append(cabecera);

      const resumen = nodo("div", undefined, "gs-gu-summary");

      const total = usuarios.length;
      const activos = usuarios.filter(u => u.activo).length;
      const admins = usuarios.filter(
        u => u.rol === "administrador"
      ).length;

      for (const [etiqueta, valor] of [
        ["Registrados", total],
        ["Activos", activos],
        ["Administradores", admins]
      ]) {
        const tarjeta = nodo("div", undefined, "gs-gu-stat");
        tarjeta.append(
          nodo("span", etiqueta),
          nodo("strong", valor)
        );
        resumen.append(tarjeta);
      }

      gestion.append(resumen);

      const listado=nodo("section",undefined,"gs-gu-panel");
      listado.append(nodo("h3",`Cuentas registradas (${usuarios.length})`));
      for(const u of usuarios) {
        const fila=nodo("div",undefined,"gs-gu-row");
        const detalle=nodo("div",undefined,"gs-gu-detail");
        detalle.append(
            nodo("strong", u.nombre),
            nodo("span", u.email || "Sin correo registrado"),
            nodo("small", `${u.rol} · ${u.activo ? "activo" : "desactivado"}`)
        );
        const acciones=nodo("div",undefined,"gs-gu-actions");
        const editar=boton("Editar datos",async()=>{
          const nuevoNombre = prompt("Nombre de usuario", u.nombre);
          if(nuevoNombre===null)return;
          const nuevoEmail = prompt(
              "Correo electrónico (opcional)",
              u.email || ""
          );
        try {
            await request(`${API}/${u.id}`, {
                method: "PATCH",
                body: {
                    nombre: nuevoNombre.trim(),
                    email: nuevoEmail.trim() || null
                }
            });

            await pintarGestion();
        } catch (e) {
            mensaje.textContent = e.message;
        }
        });
        const cambiarRol=boton(u.rol==="administrador"?"Hacer usuario":"Hacer administrador",async()=>{
          const nuevo=u.rol==="administrador"?"usuario":"administrador";
          if(!confirm(`¿Cambiar el rol de ${u.nombre} a ${nuevo}?`))return;
          try{await request(`${API}/${u.id}/rol`,{method:"PATCH",body:{rol:nuevo}});await pintarGestion();}
          catch(e){mensaje.textContent=e.message;}
        });
        const cambiarEstado=boton(u.activo?"Desactivar":"Activar",async()=>{
          if (!confirm(
            `¿${u.activo ? "Desactivar" : "Activar"} la cuenta ${u.nombre}?`
        )) return;
          try{await request(`${API}/${u.id}/estado`,{method:"PATCH",body:{activo:!u.activo}});await pintarGestion();}
          catch(e){mensaje.textContent=e.message;}
        });
        if(sesion.usuario?.id===u.id) {
          cambiarRol.disabled=true; cambiarEstado.disabled=true;
        }
        acciones.append(editar,cambiarRol,cambiarEstado);
        fila.append(detalle,acciones);listado.append(fila);
      }
      gestion.append(listado);
    }
    function actualizarSesion(e) {
      sesion.usuario = e?.detail?.modo==="autenticado" ? e.detail.usuario : null;
      void pintarGestion();
    }
    document.addEventListener("geosocial:sesion",actualizarSesion);
    if(token()) {
      void request("/api/mi-perfil").then(u=>{sesion.usuario=u;void pintarGestion();})
        .catch(()=>{void pintarGestion();});
    } else {void pintarGestion();}
  };
  if(document.readyState==="loading") document.addEventListener("DOMContentLoaded",inicio,{once:true});
  else inicio();
})();
