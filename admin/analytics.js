const operations = (() => {
  const el = id => document.getElementById(id);
  let map, markers, bounds, revision = 0, tracking = false;
  const visible = () => authorized && tab === 'overview' && !document.hidden;
  const money = n => Math.round(n).toLocaleString('pt-PT') + ' Kz';
  function clear() {
    revision++;
    map?.remove();
    map = markers = bounds = null;
    el('sales').replaceChildren();
    el('fleet-info').textContent = '';
  }
  async function sales(version) {
    const panel = el('sales');
    try {
      const rows = checked(await client.rpc('admin_sales_days', {p_days:Number(el('days').value)}));
      if (version !== revision || !visible()) return;
      const sum = key => rows.reduce((n,row) => n + Number(row[key]),0);
      const gross = sum('gross'), count = sum('deliveries');
      const totals = node('div');
      totals.className = 'figures';
      for (const [label, value] of [['Vendas brutas',money(gross)],['Taxas de entrega',money(sum('fees'))],['Média por pedido',count ? money(gross/count) : '—']]) {
        const field = node('div');
        field.append(node('small',label),node('strong',value));
        totals.append(field);
      }
      const chart = node('div'), hint = node('p');
      chart.className = 'bars';
      hint.className = 'readout';
      const peak = Math.max(1,...rows.map(row=>row.gross));
      rows.forEach((row,i)=>{
        const button = node('button'), bar = node('span');
        button.type = 'button';
        const date = row.day.slice(5).split('-').reverse().join('/');
        const caption = date+' · '+row.deliveries+' entregas · '+money(row.gross)+' · Taxas '+money(row.fees);
        button.setAttribute('aria-label',caption);
        bar.style.height = (100*row.gross/peak)+'%';
        button.append(bar);
        if (rows.length===7 || i%6===0) button.append(node('small',date.slice(0,2)));
        const show = () => {
          chart.querySelector('.chosen')?.classList.remove('chosen');
          button.classList.add('chosen');
          hint.textContent = caption;
        };
        button.onfocus = button.onclick = button.onmouseenter = show;
        chart.append(button);
        if (i===rows.length-1) show();
      });
      panel.replaceChildren(totals,chart,hint);
    } catch {
      if (version===revision) panel.textContent='Vendas indisponíveis. Tente actualizar.';
    }
  }
  function center() {
    if (map && bounds?.length) map.fitBounds(bounds,{padding:[28,28],maxZoom:15});
  }
  async function positions(version) {
    if (tracking || !visible()) return;
    tracking = true;
    try {
      if (!map) {
        map = L.map('fleet').setView([-15.195,12.154],13);
        L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png',{
          attribution:'© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a>',maxZoom:19
        }).addTo(map);
        markers = L.layerGroup().addTo(map);
      }
      map.invalidateSize();
      const rows = checked(await client.rpc('admin_delivery_positions').abortSignal(AbortSignal.timeout(9000)));
      if (version!==revision || !visible()) return;
      const first = !bounds?.length;
      markers.clearLayers();
      bounds = rows.map(row=>{
        const point = [row.latitude,row.longitude];
        const title = node('span',(row.display_name || 'Entregador')+' · '+formatTime(row.updated_at));
        L.circleMarker(point,{radius:9,color:'#fff',weight:3,fillColor:'#e85214',fillOpacity:1})
          .bindTooltip(title,{permanent:rows.length<4,direction:'top'}).addTo(markers);
        return point;
      });
      if (first) center();
      el('center-map').disabled = !bounds.length;
      el('fleet-info').textContent=(rows.length ? rows.length+' em rota' : 'Sem posições recentes')+' · GPS dos últimos 2 min · Actualização a cada 10 s';
    } catch {
      if (version===revision) {
        markers?.clearLayers();
        bounds = null;
        el('fleet-info').textContent='Localizações indisponíveis. Nova tentativa automática em 10 s.';
      }
    } finally { tracking = false; }
  }
  function update(){
    if (!visible()) return;
    revision++;
    sales(revision);
    positions(revision);
  }
  el('days').onchange = update;
  el('center-map').onclick = center;
  setInterval(()=>positions(revision),10000);
  setInterval(()=>{if (visible() && !saving && !$('dialog').open) action(load);},60000);
  document.addEventListener('visibilitychange',()=>document.hidden ? clear() : update());
  return {clear,update};
})();
