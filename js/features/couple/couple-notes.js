let recDraft='';
const RECP={ela:['💕 Tô pensando em você','🤗 Preciso de um abraço','🍫 Bateu vontade de chocolate','😴 Hoje preciso de colo e sossego','📞 Pode me ligar?','🌙 Boa noite, amor'],ele:['💕 Tô pensando em você','🤗 Quer um abraço?','☕ Vamos tomar um café?','🛒 Vou ao mercado, quer algo?','📞 Posso te ligar?','🌙 Boa noite, amor']};
const nmR=r=>r==='ela'?(S.her||'Ela'):(S.him||'Ele');
function vRec(){if(S.role!=='ela'&&S.role!=='ele')return '';const me=S.role,o=me==='ela'?'ele':'ela',un=S.rec.filter(x=>x.from===o&&!x.seen),sent=S.rec.filter(x=>x.from===me).slice(-3).reverse();
return (un.length?`<div class="box"><h2>💌 ${un.length===1?'Recado':'Recados'} de ${esc(nmR(o))}</h2>${un.map(x=>`<div class="al ag-ide"><b>${esc(x.txt)}</b> <small>· ${esc(x.time)}</small><p style="margin:8px 0 0"><button class="ghost" data-rv="${x.id}">Visto ✓</button></p></div>`).join('')}</div>`:'')
+`<details class="box" id="recado-form"><summary style="cursor:pointer;font-weight:700"><span>💌 Mandar um recado</span><span class="recado-close">Fechar ✕</span></summary><div class="chips" style="margin-top:10px">${RECP[me].map((t,i)=>`<button class="chip" data-rs="${i}">${esc(t)}</button>`).join('')}</div><label for="rcin">Ou escreva o seu</label><div class="row" style="flex-wrap:nowrap"><input id="rcin" maxlength="80" value="${esc(recDraft)}" placeholder="Ex.: Saudade de você" style="flex:1"><button class="ghost" id="rsend">Enviar</button></div>${sent.length?`<p class="sub" style="margin:12px 0 4px">Enviados (toque para desfazer):</p><div class="chips">${sent.map(x=>`<button class="chip" data-ru="${x.id}">${esc(x.txt)} ✕${x.seen?' · visto':''}</button>`).join('')}</div>`:''}</details>`}
const IDC=[['fil','🎬','Filme ou série'],['lug','📍','Lugar'],['pre','🎁','Presente'],['com','🍽️','Comida'],['out','✨','Outro']];
function vIde(){const who=[S.her||'Ela',S.him||'Ele','Os dois'],all=S.ideas,l=all.filter(x=>ideF==='all'||x.c===ideF),pen=l.filter(x=>!x.done),dn=l.filter(x=>x.done),pl={fil:'Ex.: Comédia romântica',lug:'Ex.: Cachoeira',pre:'Ex.: Perfume',com:'Ex.: Rodízio de pizza',out:'Ex.: Fazer um piquenique'}[ideC];
const card=x=>{const C=IDC.find(y=>y[0]===x.c)||IDC[4];return `<div class="al ag-ide${x.done?' dn':''}"><b>${C[1]} ${esc(x.ti)}</b>${x.who?` <small>· ${esc(x.who)}</small>`:''}${x.note?`<p style="margin:6px 0 0">${esc(x.note)}</p>`:''}<p style="margin:8px 0 0;display:flex;gap:8px;flex-wrap:wrap">${x.done?'':`<button class="ghost" data-ida="${x.id}">📅 Agendar</button>`}<button class="ghost" data-idd="${x.id}">${x.done?'Reabrir':'Já fizemos ✓'}</button><button class="ghost" data-idx="${x.id}">Excluir</button></p></div>`};
return `<div class="hd"><div><h1>Ideias do casal</h1><p class="sub">Filmes, lugares, presentes e programas para fazer depois.</p></div><button class="ghost" id="sw">Trocar</button></div>`
+`<div class="chips">${IDC.map(y=>`<button class="chip" aria-pressed="${ideC===y[0]}" data-idc="${y[0]}">${y[1]} ${y[2]}</button>`).join('')}</div><label for="iti">Qual é a ideia?</label><input id="iti" maxlength="60" value="${esc(ideT)}" placeholder="${pl}"><label for="ino">Observação (opcional)</label><input id="ino" maxlength="120" value="${esc(ideN)}" placeholder="Link, preço, onde fica..."><label>Quem sugeriu? (opcional)</label><div class="seg wrap">${who.map(x=>`<button aria-pressed="${ideW===x}" data-idw="${esc(x)}">${esc(x)}</button>`).join('')}</div><button class="cta" id="isave">Adicionar à lista</button>`
+`<h2 style="margin-top:22px">Lista</h2><div class="chips"><button class="chip" aria-pressed="${ideF==='all'}" data-idf="all">Todas (${all.length})</button>${IDC.map(y=>`<button class="chip" aria-pressed="${ideF===y[0]}" data-idf="${y[0]}">${y[1]} ${all.filter(x=>x.c===y[0]).length}</button>`).join('')}</div>`
+(pen.length?pen.map(card).join(''):`<div class="empty">Nenhuma ideia ${ideF==='all'?'ainda':'nesta categoria'}.</div>`)
+(dn.length?`<h2 style="margin-top:22px">Já feitas ✓</h2>`+dn.map(card).join(''):'')}


function ccSetRecadoOpen(open){
const form=document.querySelector('#recado-form');
if(!form||form.open===open)return;
const change=()=>{form.open=open};
if(typeof document.startViewTransition==='function'){
const transition=document.startViewTransition(change);
transition.finished.catch(()=>{});
}else change();
}
function bindCoupleNotes(){
const q=s=>document.querySelector(s);
const recForm=q('#recado-form');
if(recForm){const summary=recForm.querySelector('summary');if(summary)summary.onclick=e=>{e.preventDefault();ccSetRecadoOpen(!recForm.open)};}
const sendRec=t=>{t=(t||'').trim();if(!t)return;const n=new Date();S.rec.push({id:Date.now(),from:S.role,txt:t,date:iso(today()),time:pad(n.getHours())+':'+pad(n.getMinutes()),seen:false});S.rec=S.rec.slice(-50);save();recDraft='';render();toast('Recado enviado 💌')};
if(q('#rcin'))q('#rcin').oninput=e=>{recDraft=e.target.value.slice(0,80)};
document.querySelectorAll('[data-rs]').forEach(b=>b.onclick=()=>sendRec(RECP[S.role][+b.dataset.rs]));
if(q('#rsend'))q('#rsend').onclick=()=>sendRec(q('#rcin').value);
if(q('#rcin'))q('#rcin').onkeydown=e=>{if(e.key==='Enter')q('#rsend').click()};
document.querySelectorAll('[data-rv]').forEach(b=>b.onclick=()=>{const x=S.rec.find(y=>String(y.id)===b.dataset.rv);if(x){x.seen=true;save();render()}});
document.querySelectorAll('[data-ru]').forEach(b=>b.onclick=()=>{S.rec=S.rec.filter(y=>String(y.id)!==b.dataset.ru);save();render()});
}


function bindCoupleIdeas(){
const q=s=>document.querySelector(s);
document.querySelectorAll('[data-idc]').forEach(b=>b.onclick=()=>{ideC=b.dataset.idc;render()});
document.querySelectorAll('[data-idf]').forEach(b=>b.onclick=()=>{ideF=b.dataset.idf;render()});
document.querySelectorAll('[data-idw]').forEach(b=>b.onclick=()=>{ideW=ideW===b.dataset.idw?'':b.dataset.idw;render()});
if(q('#iti'))q('#iti').oninput=e=>{ideT=e.target.value};
if(q('#ino'))q('#ino').oninput=e=>{ideN=e.target.value};
if(q('#isave'))q('#isave').onclick=()=>{const ti=ideT.trim();if(!ti){toast('Escreva a ideia');return}S.ideas.push({id:Date.now(),c:ideC,ti,note:ideN.trim(),who:ideW,done:false});save();ideT='';ideN='';ideW='';render();toast('Ideia salva 💡')};
document.querySelectorAll('[data-idd]').forEach(b=>b.onclick=()=>{const x=S.ideas.find(y=>String(y.id)===b.dataset.idd);if(x){x.done=!x.done;save();render()}});
document.querySelectorAll('[data-idx]').forEach(b=>b.onclick=()=>{S.ideas=S.ideas.filter(y=>String(y.id)!==b.dataset.idx);save();render()});
document.querySelectorAll('[data-ida]').forEach(b=>b.onclick=()=>{const x=S.ideas.find(y=>String(y.id)===b.dataset.ida);if(!x)return;agT='ati';agTi=x.ti;agE='';agH='';selD=iso(today());tab='cal';render();scrollTo(0,0);toast('Escolha o dia no calendário e toque em Adicionar',5000)});
}
