"use strict";
(() => {
  function montar() {
    const root = document.getElementById('gsDashboard');
    if (!root || root.dataset.montado) return;
    root.dataset.montado = '1';
    root.innerHTML = `<div class="gs-module-heading"><h2>Consulta personalizada</h2>
      <p>
        Explora un indicador específico por fuente, año y
        nivel geográfico disponible.
      </p>
      </div>
    <div class="gs-module-filters"><label>Fuente <select data-k="fuente"></select></label><label>Año <select data-k="anio"></select></label><label>Indicador <select data-k="indicador"></select></label><label>Nivel <select data-k="nivel"></select></label><button type="button" data-k="consultar">Consultar</button></div>
        <div class="gs-dashboard-vistas">
      <label for="gsDashboardTipoVista">Visualización</label>
      <select id="gsDashboardTipoVista" data-k="vista">
        <option value="ranking">Clasificación territorial</option>
        <option value="distribucion">Distribución por rangos</option>
        <option value="tabla">Tabla resumida</option>
        <option value="dona">Gráfica de dona (porcentajes)</option>
      </select>
    </div>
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

    let ultimaConsulta = null;

    function pintarVisualizacion() {
      const area = detalle.querySelector('[data-viz="resultado"]');

      if (!area || !ultimaConsulta) return;

      area.replaceChildren();

      const { filas, item, nivelConsultado } = ultimaConsulta;
      const tipo = el("vista").value;
      const esPorcentaje = item?.unidad === "porcentaje";

      const formatoValor = valor =>
        formatear(valor) + (esPorcentaje ? " %" : "");

      const texto = (tag, contenido, clase = "") => {
        const nodo = document.createElement(tag);
        nodo.className = clase;
        nodo.textContent = contenido;
        return nodo;
      };

      function codigoEnlazado(cvegeo) {
        if (item?.fuente !== "censo" ||
            !["ageb", "manzana"].includes(nivelConsultado)) {
          return texto("span", cvegeo);
        }
        const boton = texto("button", cvegeo, "gs-cvegeo-enlace");
        boton.type = "button";
        boton.title = `Localizar ${nivelConsultado} ${cvegeo} en el mapa`;
        boton.setAttribute("aria-label", boton.title);
        boton.addEventListener("click", () => {
          document.dispatchEvent(new CustomEvent("geosocial:ir-zona", {
            detail: {
              cvegeo,
              nivel: nivelConsultado,
              indicador: item.clave
            }
          }));
        });
        return boton;
      }

      if (!filas.length) {
        area.append(texto("p", "No hay valores numéricos disponibles."));
        return;
      }
      
      if (tipo === "dona") {
        area.append(
          texto("h3", "Distribución porcentual del indicador")
        );

        const esEicMunicipal =
          item?.fuente === "eic" &&
          nivelConsultado === "municipio" &&
          esPorcentaje &&
          filas.length === 1;

        if (!esEicMunicipal) {
          area.append(
            texto(
              "p",
              "La gráfica de dona está disponible para los " +
              "indicadores porcentuales municipales de la EIC 2025. " +
              "Para los datos territoriales del Censo 2020, " +
              "utiliza clasificación, distribución por rangos o tabla.",
              "gs-module-note"
            )
          );
          return;
        }

        const valor = filas[0].valor;

        if (valor < 0 || valor > 100) {
          area.append(
            texto("p", "El porcentaje no está dentro del rango de 0 a 100.")
          );
          return;
        }

        const contenedor = texto("div", "", "gs-viz-dona-layout");

        const grafica = texto("div", "", "gs-viz-dona-grafica");

        grafica.style.background = `conic-gradient(
          #238b86 0% ${valor}%,
          #e4eeed ${valor}% 100%
        )`;

        grafica.setAttribute("role", "img");
        grafica.setAttribute(
          "aria-label",
          `${formatoValor(valor)} del indicador seleccionado`
        );

        const centro = texto("div", "", "gs-viz-dona-centro");

        centro.append(
          texto("strong", formatoValor(valor)),
          texto("span", "Indicador")
        );

        grafica.append(centro);

        const leyenda = texto("div", "", "gs-viz-dona-leyenda");

        leyenda.append(
          texto("strong", item.nombre),
          texto("p", `${formatoValor(valor)} en la categoría medida`),
          texto(
            "p",
            `${formatoValor(100 - valor)} en el complemento ` +
            "de respuestas válidas"
          )
        );

        contenedor.append(grafica, leyenda);
        area.append(contenedor);

        area.append(
          texto(
            "p",
            "Porcentaje municipal derivado de microdatos EIC 2025. " +
            "El complemento se refiere al denominador válido del " +
            "indicador, no necesariamente a toda la población " +
            "o todas las viviendas del municipio. " +
            "No se han calculado medidas de precisión muestral.",
            "gs-module-note"
          )
        );

        return;
      }

      const ordenadas = [...filas].sort(
        (a, b) => b.valor - a.valor
      );

      if (tipo === "ranking") {
        area.append(
          texto(
            "h3",
            filas.length === 1
              ? "Valor del indicador"
              : "Territorios con los diez valores más altos"
          )
        );

        const escala = filas.length === 1 && esPorcentaje
          ? 100
          : Math.max(1, ...ordenadas.slice(0, 10)
              .map(fila => Math.abs(fila.valor)));

        for (const fila of ordenadas.slice(0, 10)) {
          const grupo = texto("div", "", "gs-viz-grupo");
          const cabecera = texto("div", "", "gs-viz-cabecera");

          cabecera.append(
            codigoEnlazado(fila.cvegeo),
            texto("strong", formatoValor(fila.valor))
          );

          const pista = texto("div", "", "gs-viz-pista");
          const barra = texto("div", "", "gs-viz-relleno");

          const ancho = Math.max(
            0,
            Math.min(100, Math.abs(fila.valor) / escala * 100)
          );

          barra.style.width = `${ancho}%`;

          pista.append(barra);
          grupo.append(cabecera, pista);
          area.append(grupo);
        }

        area.append(
          texto(
            "p",
            filas.length === 1
              ? "Resultado correspondiente a la unidad geográfica consultada."
              : "Orden descendente de valores. La clasificación no implica una prioridad de intervención social.",
            "gs-module-note"
          )
        );
      }

      if (tipo === "distribucion") {
        area.append(
          texto("h3", "Distribución de territorios por rangos")
        );

        if (filas.length === 1) {
          area.append(
            texto(
              "p",
              "La distribución requiere varios territorios. " +
              "Este indicador solo tiene un resultado para la selección."
            )
          );
          return;
        }

        const valores = filas.map(fila => fila.valor);
        const minimo = Math.min(...valores);
        const maximo = Math.max(...valores);

        const cantidad = minimo === maximo ? 1 : 6;
        const amplitud = cantidad === 1
          ? 1
          : (maximo - minimo) / cantidad;

        const rangos = Array.from(
          { length: cantidad },
          (_, indice) => ({
            desde: minimo + indice * amplitud,
            hasta: indice === cantidad - 1
              ? maximo
              : minimo + (indice + 1) * amplitud,
            frecuencia: 0
          })
        );

        for (const valor of valores) {
          const indice = cantidad === 1
            ? 0
            : Math.min(
                cantidad - 1,
                Math.floor((valor - minimo) / amplitud)
              );

          rangos[indice].frecuencia++;
        }

        const mayorFrecuencia = Math.max(
          1,
          ...rangos.map(r => r.frecuencia)
        );

        rangos.forEach((rango, indice) => {
          const grupo = texto("div", "", "gs-viz-grupo");
          const cabecera = texto("div", "", "gs-viz-cabecera");

          const etiqueta = cantidad === 1
            ? formatoValor(minimo)
            : `${formatear(rango.desde)} – ${formatear(rango.hasta)}`;

          cabecera.append(
            texto("span", `Rango ${indice + 1}: ${etiqueta}`),
            texto("strong", `${rango.frecuencia} territorios`)
          );

          const pista = texto("div", "", "gs-viz-pista");
          const barra = texto("div", "", "gs-viz-relleno");

          barra.style.width =
            `${rango.frecuencia / mayorFrecuencia * 100}%`;

          pista.append(barra);
          grupo.append(cabecera, pista);
          area.append(grupo);
        });

        area.append(
          texto(
            "p",
            `Se agruparon ${filas.length} unidades geográficas ` +
            "en intervalos de igual amplitud. Los rangos son descriptivos.",
            "gs-module-note"
          )
        );
      }

      if (tipo === "tabla") {
        area.append(
          texto("h3", "Tabla de resultados")
        );

        const envoltura = texto("div", "", "gs-viz-tabla-wrap");
        const tabla = document.createElement("table");
        tabla.className = "gs-viz-tabla";

        const encabezado = document.createElement("thead");
        const filaEncabezado = document.createElement("tr");

        ["Posición", "CVEGEO", "Valor"].forEach(nombre => {
          filaEncabezado.append(texto("th", nombre));
        });

        encabezado.append(filaEncabezado);

        const cuerpo = document.createElement("tbody");

        ordenadas.slice(0, 20).forEach((fila, indice) => {
          const tr = document.createElement("tr");

          tr.append(
            texto("td", String(indice + 1)),
            (() => {
              const td = document.createElement("td");
              td.append(codigoEnlazado(fila.cvegeo));
              return td;
            })(),
            texto("td", formatoValor(fila.valor))
          );

          cuerpo.append(tr);
        });

        tabla.append(encabezado, cuerpo);
        envoltura.append(tabla);
        area.append(envoltura);

        area.append(
          texto(
            "p",
            `Mostrando ${Math.min(20, ordenadas.length)} de ` +
            `${ordenadas.length} resultados con dato, ordenados ` +
            "de mayor a menor.",
            "gs-module-note"
          )
        );
      }
    }

    async function consultar() {
      if (!indicador.value || !nivel.value) return;
      ultimaConsulta = null;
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
        ultimaConsulta = {
          filas,
          item,
          nivelConsultado: nivel.value
        };

        const areaGrafica = document.createElement("div");
        areaGrafica.dataset.viz = "resultado";
        areaGrafica.className = "gs-dashboard-visualizacion";

        detalle.append(areaGrafica);

        pintarVisualizacion();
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
    el("vista").addEventListener(
      "change",
      pintarVisualizacion
    );
    async function cargarCatalogo() {
      try {
        const r = await fetch('/api/catalogo/indicadores', {
          cache: 'no-store'
        });

        if (!r.ok) throw new Error(`HTTP ${r.status}`);

        const data = await r.json();
        catalogo = data.indicadores || [];

        opciones(
          fuente,
          unico(catalogo.map(i => i.fuente)),
          f => f === 'censo'
            ? 'Censo INEGI'
            : f === 'eic'
              ? 'Encuesta Intercensal'
              : f
        );

        actualizarAnio();
        await consultar();

      } catch (e) {
        estado.textContent = `Error al obtener catálogo: ${e.message}`;
      }
    }

    document.addEventListener(
      'geosocial:datos-actualizados',
      cargarCatalogo
    );

    void cargarCatalogo();
  }

  document.addEventListener("DOMContentLoaded", montar, { once: true });
})();
