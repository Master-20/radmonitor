const $ = id => document.getElementById(id);
const number = (x, digits=5) => x.toLocaleString('ru-RU', {
  minimumFractionDigits: digits, maximumFractionDigits: digits
});
const date = iso => iso.slice(0,10).split('-').reverse().join('.');
const time = iso => date(iso) + ' · ' + iso.slice(11,19);
let period = 'week', sort = 'time', order = 'desc', filters = {};
let graph, overviewRun = 0, tableRun = 0, stationBeforeDemo;
const mode = () => $('demo').checked;
const today = () => mode() ? '2026-12-15' : new Date().toISOString().slice(0,10);
const endpoint = method => '/stations/' + $('station').value + '/' + method;

async function get(url) {
  const response = await fetch(url);
  const data = await response.json();
  if (!response.ok) throw Error(typeof data.detail === 'string' ? data.detail : 'Проверьте параметры запроса.');
  return data;
}
function message(id, text='') {
  $(id).hidden = !text;
  $(id).textContent = text;
}
function errorText(error) {
  return error instanceof TypeError ? 'Нет связи с сервером.' : error.message;
}

// На шкале отмечена доля измерения от 0,25 мкЗв/ч. Это масштаб, не порог безопасности.
function meter(value) {
  const marks = [];
  for (let i=0; i<=60; i++) {
    const color = i/60 < value/0.25 ? '#1b3217' : '#1b32173d';
    marks.push('<path transform="rotate(' + (-110+i*220/60) + ' 160 161)" d="M160 14v' +
      (i%5 ? 13 : 22) + '" stroke="' + color + '" stroke-width="3.5"/>');
  }
  $('ticks').innerHTML = marks.join('');
}
function drawChart(data) {
  const ctx = $('chart').getContext('2d');
  const fill = ctx.createLinearGradient(0,0,0,190);
  fill.addColorStop(0,'rgba(192,246,117,.32)');
  fill.addColorStop(1,'rgba(192,246,117,0)');
  const hourly = data.interval === 'hour';
  const labels = data.series.map(x => hourly ? x.start.slice(11,16) : date(x.start).slice(0,5));
  $('range').textContent = date(data.start) + ' — ' + date(data.as_of) +
    ' · среднее ' + (hourly ? 'по часам' : 'по дням') + ', мкЗв/ч';
  for (const id of ['minimum','average','maximum']) $(id).textContent = number(data[id]);
  $('count').textContent = number(data.count,0);
  const ticks = {color:'#a4aeb9',maxRotation:0,font:{size:11}};
  graph = new Chart(ctx, {
    type:'line',
    data:{labels,datasets:[{data:data.series.map(x=>x.average),borderColor:'#c0f675',
      borderWidth:2.5,pointRadius:labels.length>12?2:4,pointHoverRadius:6,
      pointBackgroundColor:'#c0f675',pointBorderColor:'#1a1e23',
      cubicInterpolationMode:'monotone',fill:true,backgroundColor:fill}]},
    options:{animation:false,maintainAspectRatio:false,interaction:{intersect:false,mode:'index'},
      plugins:{legend:{display:false},tooltip:{callbacks:{
        label:c=>number(c.parsed.y)+' мкЗв/ч',
        afterLabel:c=>'Замеров: '+data.series[c.dataIndex].count}}},
      scales:{x:{ticks:{...ticks,maxTicksLimit:7},grid:{display:false}},
        y:{ticks:{...ticks,maxTicksLimit:5,callback:n=>number(n,5)},grid:{color:'#32383f'},
          border:{display:false},grace:'8%'}}}
  });
}
async function overview() {
  const run = ++overviewRun;
  graph?.destroy();
  graph = null;
  message('notice');
  $('chartMsg').textContent = 'Загрузка измерений…';
  $('status').textContent = 'Загрузка';
  $('range').textContent = '';
  for(const id of ['minimum','average','maximum','count','dose','stamp','cpm']) $(id).textContent='—';
  meter(0);
  $('subtitle').textContent = 'Safecast · '+$('station').value+' · LND 7128 EC';
  const params = new URLSearchParams({demo:mode()});
  get(endpoint('current')+'?'+params).then(data=>{
    if (run!==overviewRun) return;
    $('dose').textContent=number(data.dose_rate,3);
    meter(data.dose_rate);
    $('cpm').textContent=data.cpm+' CPM';
    $('stamp').textContent=time(data.captured_at).slice(0,-3)+' UTC';
    $('status').textContent={archive:'Архив',fresh:'Актуально',stale:'Устарело'}[data.status];
  }).catch(e=>{
    if (run!==overviewRun) return;
    $('status').textContent='Нет данных';
    message('notice',errorText(e)+' Обновите данные или выберите архивный режим.');
  });
  params.set('period',period);
  try {
    const data=await get(endpoint('history')+'?'+params);
    if(run!==overviewRun)return;
    $('chartMsg').textContent='';
    drawChart(data);
  } catch(e) {
    if(run===overviewRun)$('chartMsg').textContent=errorText(e);
  }
}

function pagination(data) {
  const parent=$('pages');
  parent.replaceChildren();
  if (!data.pages) return;
  const {page,pages}=data;
  const numbers = [1,page-1,page,page+1,pages].filter(x=>x>0 && x<=pages);
  let prev=0;
  for(const n of new Set(numbers)) {
    if(n-prev>1)parent.append('…');
    const button=document.createElement('button');
    button.textContent=n;
    button.setAttribute('aria-label','Страница '+n);
    if(n===page)button.setAttribute('aria-current','page');
    button.onclick=()=>loadTable(n);
    parent.append(button);
    prev=n;
  }
}

async function loadTable(page=1) {
  const run=++tableRun;
  const query=new URLSearchParams({...filters,demo:mode(),sort,order,page,page_size:$('size').value});
  const url=endpoint('measurements')+'?'+query;
  $('rows').replaceChildren();
  $('pages').replaceChildren();
  $('total').textContent='Загрузка…';
  $('request').href=url;
  $('request').textContent='GET '+url;
  $('json').textContent='';
  message('tableMsg');
  for(const button of document.querySelectorAll('[data-sort]')){
    button.parentElement.setAttribute('aria-sort',button.dataset.sort===sort ?
      (order==='asc'?'ascending':'descending'):'none');
  }
  try {
    const data=await get(url);
    if(run!==tableRun)return;
    $('json').textContent=JSON.stringify(data,null,2);
    $('total').textContent='Найдено '+number(data.total,0)+' из '+number(data.before_filter,0);
    for(const item of data.items) {
      const row=$('rows').insertRow();
      for(const value of [time(item.time),item.cpm,number(item.dose_rate)])row.insertCell().textContent=value;
    }
    if(!data.items.length)message('tableMsg','Нет измерений. Измените диапазон или сбросьте фильтры.');
    pagination(data);
  }catch(e){
    if(run!==tableRun)return;
    $('total').textContent='';
    message('tableMsg',errorText(e));
  }
}
function apply() {
  filters={};
  for(const id of ['start','end','min_dose','max_dose']) {
    if($(id).value!=='')filters[id]=$(id).value;
  }
  loadTable();
}
function resetTable() {
  const end=today(), start=new Date(end);
  start.setUTCDate(start.getUTCDate()-({day:0,week:6,month:29}[period]));
  for(const id of ['start','end']){
    $(id).max=end;
    $(id).min=mode()?'2026-11-16':'';
  }
  $('start').value=start.toISOString().slice(0,10);
  $('end').value=end;
  $('min_dose').value=$('max_dose').value='';
  sort='time';
  order='desc';
  apply();
}
function refresh() {
  overview();
  resetTable();
}
$('filters').onsubmit=e=>{e.preventDefault();apply()};
$('size').onchange=()=>loadTable();
$('clear').onclick=resetTable;
$('reload').onclick=()=>{overview();loadTable()};
$('station').onchange=refresh;
$('demo').onchange=()=>{
  if(mode()){
    stationBeforeDemo=$('station').value;
    $('station').value='pointcast:10022';
  } else $('station').value=stationBeforeDemo || 'pointcast:10022';
  $('station').disabled=mode();
  refresh();
};
for(const button of document.querySelectorAll('[data-sort]')){
  button.onclick=()=>{
    order=sort===button.dataset.sort && order==='desc'?'asc':'desc';
    sort=button.dataset.sort;
    loadTable();
  };
}
for(const button of document.querySelectorAll('[data-p]')){
  button.onclick=()=>{
    period=button.dataset.p;
    for(const item of $('periods').children)item.setAttribute('aria-pressed',String(item===button));
    refresh();
  };
}
async function init(){
  try{
    const data=await get('/stations');
    for(const [id,name] of Object.entries(data.stations))$('station').add(new Option(name,id));
    $('demo').checked=new URLSearchParams(location.search).get('demo')==='true';
    $('demo').onchange();
  }catch(e){message('notice',errorText(e)+' Перезагрузите страницу.')}
}
init();
