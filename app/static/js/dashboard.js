"use strict";
(() => {
  function montar() {
    const root = document.getElementById('gsDashboard');
    if (!root || root.dataset.montado) return;
    root.dataset.montado = '1';
    root.innerHTML = `<div class="gs-module-heading"><h2>Dashboard de indicadores</h2><p>Consultas por fuente, año y nivel territorial. Los resultados de encuesta son preliminares.</p></div>
    <div class="gs-module-filters"><label>Fuente <select data-k="fuente"></select></label><label>Año <select data-k="anio"></select></label><label>Indicador <select data-k="indicador"></select></label><label>Nivel <select data-k="nivel"></select></label><button type="button" data-k="consultar">Consultar</button></div>
    <p data-k="status" role="status"></p><div class="gs-stats" data-k="stats"></div><div data-k="detalle"></div>`;
    const el = k => root.querySelector(`[data-k="${k}"]`);
    const fuente = el('fuente'), anio = el('anio'), indicador = el('indicador'), nivel = el('nivel');
    const estado = el('status'), stats = el('stats'), detalle = el('detalle');
    let catalogo = [], abort = null;
    const unico = a => [...new Set(a)];
    const opciones = (select, values, etiqueta = x => x) => {
      const previo = select.value;
      select.replaceChildren(...values.map(v => { const o = document.createElement('option'); o.value = String(v); o.textContent = etiqueta(v); return o; }));
      if (values.map(String).includes(previo)) select.value = previo;
    };
    const filtrar = () => catalogo.filter(i => i.fuente === fuente.value && String(i.anio) === anio.value);
    function actualizarAnio() {
      opciones(anio, unico(catalogo.filter(i=>i.fuente===fuente.value).map(i=>i.anio)).sort());
      actualizarIndicador();
    }
    function actualizarIndicador() {
      const items = filtrar();
      opciones(indicador, unico(items.map(i=>i.clave)), clave => items.find(i=>i.clave===clave)?.nombre || clave);
      actualizarNivel();
    }
    function actualizarNivel() {
      const i = filtrar().find(i=>i.clave===indicador.value);
      opciones(nivel, i?.niveles || [], n => ({ageb:'AGEB urbana',manzana:'Manzana',municipio:'Municipio',localidad:'Localidad'}[n]||n));
    }
    const formatear = n => Number.isFinite(n) ? n.toLocaleString('es-MX',{maximumFractionDigits:3}) : 'Sin dato';
    const ponerTarjeta = (titulo, valor) => {
      const div=document.createElement('div'); div.className='gs-stat';
      const v=document.createElement('strong'); v.textContent=valor;
      const t=document.createElement('span'); t.textContent=titulo;
      div.append(v,t); stats.append(div);
    };
    async function consultar() {
      if (!indicador.value || !nivel.value) return;
      abort?.abort(); abort=new AbortController();
      estado.textContent='Consultando valores...'; stats.replaceChildren(); detalle.replaceChildren();
      const p=new URLSearchParams({fuente:fuente.value,anio:anio.value,indicador:indicador.value,nivel:nivel.value,limit:'10000'});
      if (fuente.value==='eic') p.set('cvegeo','30039');
      const token=window.GeoSocialSesion?.token?.();
      try {
        const r=await fetch(`/api/indicadores/valores?${p}`,{signal:abort.signal,headers:token?{Authorization:`Bearer ${token}`}:{}});
        const data=await r.json();
        if (!r.ok) throw new Error(typeof data.detail==='string'?data.detail:`HTTP ${r.status}`);
        const filas=(data.resultados||[]).filter(x=>typeof x.valor==='number'&&Number.isFinite(x.valor));
        const item=filtrar().find(i=>i.clave===indicador.value);
        const sufijo=item?.unidad==='porcentaje'?' %':'';
        ponerTarjeta('Territorios con dato',formatear(filas.length));
        if (filas.length===1) {
          ponerTarjeta('Valor territorial',`${formatear(filas[0].valor)}${sufijo}`);
        } else if (filas.length) {
          const vals=filas.map(x=>x.valor);
          ponerTarjeta('Valor mínimo',`${formatear(Math.min(...vals))}${sufijo}`);
          ponerTarjeta('Valor máximo',`${formatear(Math.max(...vals))}${sufijo}`);
        }
        estado.textContent=`${item?.nombre||indicador.value} · ${fuente.value.toUpperCase()} ${anio.value} · ${nivel.value}`;
        const nota=document.createElement('p'); nota.className='gs-module-note';
        nota.textContent=data.aviso || (filas.length>1?'Valores por unidad territorial. No se suman ni promedian indicadores de diferente naturaleza.':'');
        detalle.append(nota);
        if(filas.length>1) {
          const titulo=document.createElement('h3'); titulo.textContent='Territorios con los valores más altos (exploratorio)'; detalle.append(titulo);
          const lista=document.createElement('ol');lista.className='gs-dashboard-ranking';
          for(const x of [...filas].sort((a,b)=>b.valor-a.valor).slice(0,10)) {
            const li=document.createElement('li');const texto=document.createElement('span');texto.textContent=`${x.cvegeo}: ${formatear(x.valor)}${sufijo}`;const barra=document.createElement('span');barra.className='gs-rank-bar';barra.style.width=`${Math.max(0,Math.min(100,Math.abs(x.valor)/(Math.max(...filas.map(z=>Math.abs(z.valor)))||1)*100))}%`;li.append(texto,barra);lista.append(li);
          }
          detalle.append(lista);
          if(fuente.value==='censo') { const a=document.createElement('p');a.className='gs-module-note';a.textContent='El orden numérico no implica prioridad social: para comparar zonas pueden necesitarse tasas y denominadores.';detalle.append(a);}
        }
        if(!filas.length) estado.textContent='No hay valores disponibles para esta selección.';
      } catch(e) {
        if(e.name==='AbortError')return;
        estado.textContent=`No se pudo consultar: ${e.message}. Si aparece 401/403, inicia sesión con permiso de consulta.`;
      }
    }
    fuente.addEventListener('change',actualizarAnio);
    anio.addEventListener('change',actualizarIndicador);
    indicador.addEventListener('change',actualizarNivel);
    el('consultar').addEventListener('click',consultar);
    (async()=>{
      try {
        const r=await fetch('/api/catalogo/indicadores');
        if(!r.ok)throw new Error(`HTTP ${r.status}`);
        const data=await r.json(); catalogo=data.indicadores||[];
        opciones(fuente,unico(catalogo.map(i=>i.fuente)),f=>f==='censo'?'Censo INEGI':f==='eic'?'Encuesta Intercensal':f);
        actualizarAnio(); await consultar();
      } catch(e) {estado.textContent=`Error al obtener catálogo: ${e.message}`;}
    })();
  }
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',montar,{once:true});else montar();
})();
