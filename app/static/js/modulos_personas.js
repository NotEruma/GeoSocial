"use strict";
(() => {
  function iniciar() {
    const perfil=document.getElementById('gsUsuario');
    const gestion=document.getElementById('gsGestionUsuarios');
    if(!perfil && !gestion)return;
    const safe=(v)=>v==null||v===''?'No disponible':String(v);
    function pintarUsuario(usuario) {
      if(!perfil)return;
      perfil.replaceChildren();
      const h=document.createElement('h2');h.textContent='Mi usuario';perfil.append(h);
      const p=document.createElement('p');p.className='gs-module-note';p.textContent='Datos de la sesión actual. No incluye contraseñas.';perfil.append(p);
      for(const [etiqueta,valor] of [['Nombre',usuario?.nombre],['Correo',usuario?.email],['Rol',usuario?.rol]]) {
        const fila=document.createElement('p');const b=document.createElement('strong');b.textContent=`${etiqueta}: `;fila.append(b,document.createTextNode(safe(valor)));perfil.append(fila);
      }
    }
    function pintarGestion(usuario) {
      if(!gestion)return;
      gestion.replaceChildren();
      const h=document.createElement('h2');h.textContent='Gestión de usuarios';gestion.append(h);
      const p=document.createElement('p');p.className='gs-module-note';
      p.textContent=usuario?.rol==='administrador'
        ?'Vista administrativa preparada. Para listar, crear, editar y desactivar cuentas faltan conectar las rutas protegidas del backend; no se muestran usuarios ficticios.'
        :'La administración de cuentas requiere rol administrador.';
      gestion.append(p);
      if(usuario?.rol==='administrador'){
        const info=document.createElement('div');info.className='gs-stat';
        info.textContent='Siguiente integración: listado real, alta de usuarios, cambio de rol y activación/desactivación con controles de acceso.';
        gestion.append(info);
      }
    }
    pintarUsuario(null);pintarGestion(null);
    document.addEventListener('geosocial:sesion',e=>{
      const usuario=e.detail?.modo==='autenticado'?e.detail.usuario:null;
      pintarUsuario(usuario); pintarGestion(usuario);
    });
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',iniciar,{once:true});else iniciar();
})();
