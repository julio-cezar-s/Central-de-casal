let agFormOpen=false;
let dtFormOpen=false;
let dtEditId=null;
const AGT=[['ati','🎯','Atividade'],['tar','✅','Tarefa'],['via','✈️','Viagem']];
const agOn=s=>S.ag.filter(x=>x.date<=s&&(x.end||x.date)>=s).sort((a,b)=>(a.h||'99').localeCompare(b.h||'99'));


const DTT=[['niv','🎂','Aniversário'],['nam','💍','Aniversário de namoro'],['mes','💕','Mesversário'],['out','⭐','Outra data']];
const dtIc=x=>DTT.find(y=>y[0]===x.t)[1];
const dtTitle=x=>x.t==='niv'?'Aniversário de '+x.ti:x.t==='mes'?(x.ti||'Mesversário'):x.t==='nam'?(x.ti||'Aniversário de namoro'):x.ti;
const dtIn=n=>n===0?'Hoje! 🎉':n===1?'Amanhã':'em '+n+' dias';
function dtNext(x){const t=today(),o=parse(x.date);if(o>=t)return o;
if(x.t==='mes'){for(let k=0;k<3;k++){const y=t.getFullYear(),m=t.getMonth()+k,last=new Date(y,m+1,0).getDate(),c=new Date(y,m,Math.min(o.getDate(),last));if(c>=t)return c}return null}
if(!x.rep)return null;for(let y=t.getFullYear();y<=t.getFullYear()+1;y++){let c=new Date(y,o.getMonth(),o.getDate());if(o.getMonth()===1&&o.getDate()===29&&c.getMonth()!==1)c=new Date(y,1,28);if(c>=t)return c}return null}
function dtHit(x,s){const d=parse(s),o=parse(x.date);if(d<o)return false;
if(x.t==='mes'){const last=new Date(d.getFullYear(),d.getMonth()+1,0).getDate();return d.getDate()===Math.min(o.getDate(),last)}
if(!x.rep)return s===x.date;const feb=o.getMonth()===1&&o.getDate()===29&&new Date(d.getFullYear(),1,29).getMonth()!==1;
return d.getMonth()===o.getMonth()&&(d.getDate()===o.getDate()||(feb&&d.getMonth()===1&&d.getDate()===28))}
function dtAge(x,c){if(x.noYear)return '';const o=parse(x.date);if(x.t==='mes'){const n=(c.getFullYear()-o.getFullYear())*12+c.getMonth()-o.getMonth();return n<=0?'':n%12===0?(n/12)+(n===12?' ano':' anos'):n+(n===1?' mês':' meses')}
if(!x.rep)return '';const n=c.getFullYear()-o.getFullYear();return n>0?n+(n===1?' ano':' anos'):''}
function dtLines(d){return S.dt.filter(x=>dtHit(x,d)).map(x=>{const a=dtAge(x,parse(d));return `<div class="al ag-esp"><b>${dtIc(x)} ${esc(dtTitle(x))}</b>${a?' · '+a:''}</div>`}).join('')}
function proxDt(){const t=today(),l=S.dt.map(x=>({x,c:dtNext(x)})).filter(y=>y.c).map(y=>({...y,n:Math.round((y.c-t)/DAY)})).filter(y=>y.n<=60).sort((a,b)=>a.n-b.n).slice(0,3);
return l.length?`<div class="box"><h2>Datas especiais</h2>${l.map(y=>{const a=dtAge(y.x,y.c);return `<div class="kv"><span>${dtIc(y.x)} ${esc(dtTitle(y.x))}${a?' · '+a:''}</span><b>${dtIn(y.n)}</b></div>`}).join('')}</div>`:''}
function vDt(){const t=today(),l=S.dt.map(x=>({x,c:dtNext(x)})).sort((a,b)=>(a.c?a.c-t:9e15)-(b.c?b.c-t:9e15)),lb={niv:'Data de nascimento',nam:'Data em que começaram',mes:'Data de início (repete todo mês)',out:'Data'}[dTp],ph=dTp==='niv'?'Nome (ex.: Ana)':dTp==='out'?'Ex.: Primeiro encontro':'Nome (opcional)';
return `<h2 style="margin-top:26px">Datas especiais</h2>`+(l.length?l.map(({x,c})=>{const a=c?dtAge(x,c):'';return `<div class="al ag-esp"><b>${dtIc(x)} ${esc(dtTitle(x))}</b> · ${c?dtIn(Math.round((c-t)/DAY)):'já passou'}<br><small>${x.noYear?x.date.slice(8,10)+'/'+x.date.slice(5,7):fd(x.date)}${a?' · '+a:''}${x.rep||x.t==='mes'?' · repete':''}</small><p style="margin:8px 0 0;display:flex;gap:8px;flex-wrap:wrap"><button class="ghost" data-dte="${x.id}">Editar</button><button class="ghost" data-dtx="${x.id}">Excluir</button></p></div>`}).join(''):`<div class="empty">Nenhuma data cadastrada.</div>`)+`<button type="button" id="dt-toggle" aria-expanded="${dtFormOpen}" aria-controls="dt-fields" style="width:100%;display:flex;align-items:center;justify-content:space-between;text-align:left;margin-top:18px;padding:14px 16px;border:1px solid var(--ln);border-radius:14px;background:var(--card);color:var(--text);font:inherit;font-weight:700"><span>${dtEditId===null?'Adicionar data especial':'Editar data especial'}</span><span aria-hidden="true" style="font-size:1.25em">${dtFormOpen?'⌃':'⌄'}</span></button><div id="dt-fields" ${dtFormOpen?'':'hidden'}><div class="chips" style="margin-top:14px">${DTT.map(y=>`<button class="chip" aria-pressed="${dTp===y[0]}" data-dtt="${y[0]}">${y[1]} ${y[2]}</button>`).join('')}</div><label for="dtn">${dTp==='out'?'O que é?':'Nome'}</label><input id="dtn" maxlength="40" value="${esc(dTn)}" placeholder="${ph}"><label for="dtd">${lb}</label><input type="date" id="dtd" value="${dD}">${dTp==='out'?`<label style="display:flex;gap:10px;align-items:center;margin-top:12px"><input type="checkbox" id="dtr" style="width:auto" ${dR?'checked':''}>Repete todo ano</label>`:''}<button class="cta" id="dtsave">Salvar data</button></div>`}
const agMk=s=>{const ty=[...new Set(agOn(s).map(x=>x.t))];if(S.dt.some(x=>dtHit(x,s)))ty.unshift('esp');return ty.length?`<span class="gm">${ty.map(t=>`<u class="${t}"></u>`).join('')}</span>`:''};
function agLine(x){const T=AGT.find(y=>y[0]===x.t),per=x.end&&x.end!==x.date?fd(x.date)+' → '+fd(x.end):'';return `<div class="al ag-${x.t}${x.done?' dn':''}"><b>${T[1]} ${esc(x.ti)}</b>${x.h?' · '+esc(x.h):''}${per?`<br><small>${per}</small>`:''}<p style="margin:8px 0 0;display:flex;gap:8px;flex-wrap:wrap">${x.t==='tar'?`<button class="ghost" data-agd="${x.id}">${x.done?'Reabrir':'Marcar como feita'}</button>`:''}<button class="ghost" data-agx="${x.id}">Excluir</button></p></div>`}
function vAg(){const d=selD,l=agOn(d),dt=parse(d),via=agT==='via';
return `<h2 id="agp" style="margin-top:20px">${d===iso(today())?'Hoje':fmt(dt)}</h2>`+dtLines(d)+(l.length?l.map(agLine).join(''):(dtLines(d)?'':`<div class="empty">Nada marcado neste dia.</div>`))+`<button type="button" id="ag-toggle" aria-expanded="${agFormOpen}" aria-controls="ag-fields" style="width:100%;display:flex;align-items:center;justify-content:space-between;text-align:left;margin-top:18px;padding:14px 16px;border:1px solid var(--ln);border-radius:14px;background:var(--card);color:var(--text);font:inherit;font-weight:700"><span>Adicionar ao calendário</span><span aria-hidden="true" style="font-size:1.25em">${agFormOpen?'⌃':'⌄'}</span></button><div id="ag-fields" ${agFormOpen?'':'hidden'}><div class="chips">${AGT.map(x=>`<button class="chip" aria-pressed="${agT===x[0]}" data-agt="${x[0]}">${x[1]} ${x[2]}</button>`).join('')}</div><label for="agti">${via?'Destino ou nome da viagem':'O que é?'}</label><input id="agti" maxlength="60" value="${esc(agTi)}" placeholder="${via?'Ex.: Praia':'Ex.: Jantar com a família'}">${via?`<label for="agte">Volta no dia</label><input type="date" id="agte" min="${d}" value="${agE}">`:`<label for="agth">Horário (opcional)</label><input type="time" id="agth" value="${agH}" style="width:140px">`}<button class="cta" id="agsave">Adicionar em ${fmt(dt)}</button></div>`}
function proxAg(){const t=iso(today()),lim=iso(addD(today(),14)),l=S.ag.filter(x=>!x.done&&(x.end||x.date)>=t&&x.date<=lim).sort((a,b)=>a.date.localeCompare(b.date)||(a.h||'').localeCompare(b.h||'')).slice(0,4);
return l.length?`<div class="box"><h2>Próximos compromissos</h2>${l.map(x=>{const T=AGT.find(y=>y[0]===x.t);return `<div class="kv"><span>${T[1]} ${esc(x.ti)}</span><b>${x.date<=t?'Hoje':fd(x.date).slice(0,5)}${x.h?' '+esc(x.h):''}</b></div>`}).join('')}</div>`:''}

function vCal(){const y=calM.getFullYear(),m=calM.getMonth(),first=new Date(y,m,1).getDay(),dias=new Date(y,m+1,0).getDate(),t=iso(today());
const ad=new Set(S.alerts.map(a=>a.date)),ed=new Set(S.role==='ela'?S.ev.filter(e=>!(S.pin&&e.lnk)).map(e=>e.date):[]),np=iso(nextPeriod()),wset=wSet();let h='';['D','S','T','Q','Q','S','S'].forEach(x=>h+=`<b>${x}</b>`);for(let i=0;i<first;i++)h+='<span></span>';
for(let d=1;d<=dias;d++){const dt=new Date(y,m,d),I=info(dt),k=kind(I.n,I.pre),s=iso(dt);h+=`<div data-day="${s}" class="${k} ${s===t?'t':''} ${s===selD?'sd':''} ${wset.has(s)?'w':''} ${ad.has(s)?'a':''} ${ed.has(s)?'e':''}">${d}${agMk(s)}</div>`}
return `<h1>Calendário</h1><p class="sub">${cycleEstimateBasis()}</p><div class="mh"><button id="pv" aria-label="Mês anterior">‹</button><h2 style="margin:0">${MESES[m]} ${y}</h2><button id="nx" aria-label="Próximo mês">›</button></div><div class="cal">${h}</div>
<div class="leg"><span><i style="background:var(--rose)"></i>Menstruação</span><span><i style="background:color-mix(in srgb,var(--sage) 45%,var(--bg))"></i>Janela fértil estimada</span><span><i style="background:var(--sage)"></i>Ovulação estimada</span><span><i style="background:repeating-linear-gradient(135deg,rgba(217,58,75,.5) 0 3px,transparent 3px 6px);border:1px solid var(--ln)"></i>Início possível</span><span><i style="background:var(--lil)"></i>Teve alerta</span>${S.role==='ela'?'<span><i style="background:var(--ink)"></i>Registro seu</span>':''}<span><i style="background:var(--pl)"></i>Agenda</span><span><i style="background:#d6479a"></i>Data especial</span></div>`+vAg()+vDt()}


function bindCalendar(){
const q=s=>document.querySelector(s);
if(q('#dt-toggle'))q('#dt-toggle').onclick=()=>{dtFormOpen=!dtFormOpen;render()};
if(q('#ag-toggle'))q('#ag-toggle').onclick=()=>{agFormOpen=!agFormOpen;render()};
document.querySelectorAll('[data-day]').forEach(b=>b.onclick=()=>{selD=b.dataset.day;agE='';render();const h=document.getElementById('agp');if(h)h.scrollIntoView({behavior:'smooth',block:'nearest'})});
document.querySelectorAll('[data-agt]').forEach(b=>b.onclick=()=>{agT=b.dataset.agt;render()});
if(q('#agti'))q('#agti').oninput=e=>{agTi=e.target.value};
if(q('#agte'))q('#agte').onchange=e=>{agE=e.target.value};
if(q('#agth'))q('#agth').onchange=e=>{agH=e.target.value};
if(q('#agsave'))q('#agsave').onclick=()=>{const ti=agTi.trim();if(!ti){toast('Escreva o que é');return}const e=agT==='via'&&agE&&agE>=selD?agE:'';S.ag.push({id:Date.now(),t:agT,ti,date:selD,end:e,h:agT==='via'?'':agH,done:false});save();agTi='';agE='';agH='';agFormOpen=false;render();toast('Adicionado ao calendário')};
document.querySelectorAll('[data-agd]').forEach(b=>b.onclick=()=>{const x=S.ag.find(y=>String(y.id)===b.dataset.agd);if(x){x.done=!x.done;save();render()}});
document.querySelectorAll('[data-agx]').forEach(b=>b.onclick=()=>{S.ag=S.ag.filter(y=>String(y.id)!==b.dataset.agx);save();render()});
document.querySelectorAll('[data-dtt]').forEach(b=>b.onclick=()=>{dTp=b.dataset.dtt;render()});
if(q('#dtn'))q('#dtn').oninput=e=>{dTn=e.target.value};
if(q('#dtd'))q('#dtd').onchange=e=>{dD=e.target.value};
if(q('#dtr'))q('#dtr').onchange=e=>{dR=e.target.checked};
document.querySelectorAll('[data-dte]').forEach(b=>b.onclick=()=>{const x=S.dt.find(y=>String(y.id)===b.dataset.dte);if(!x)return;dtEditId=x.id;dTp=x.t;dTn=x.ti||'';dD=x.date;dR=!!x.rep;dtFormOpen=true;render();const fields=document.getElementById('dt-fields');if(fields)fields.scrollIntoView({behavior:'smooth',block:'center'});const name=document.getElementById('dtn');if(name)name.focus()});
if(q('#dtsave'))q('#dtsave').onclick=()=>{const ti=dTn.trim();if((dTp==='niv'||dTp==='out')&&!ti){toast('Escreva o nome');return}if(!dD){toast('Escolha a data');return}const data={t:dTp,ti,date:dD,rep:dTp==='out'?dR:true};if(dtEditId!==null){const x=S.dt.find(y=>String(y.id)===String(dtEditId));if(x)Object.assign(x,data);else{toast('Não foi possível localizar a data');return}}else S.dt.push({id:Date.now(),...data});save();dtEditId=null;dTn='';dD='';dR=false;dtFormOpen=false;render();toast('Data salva 🎉')};
document.querySelectorAll('[data-dtx]').forEach(b=>b.onclick=()=>{S.dt=S.dt.filter(x=>String(x.id)!==b.dataset.dtx);save();render()});
if(q('#pv')){q('#pv').onclick=()=>{calM=new Date(calM.getFullYear(),calM.getMonth()-1,1);render()};q('#nx').onclick=()=>{calM=new Date(calM.getFullYear(),calM.getMonth()+1,1);render()}}

}
