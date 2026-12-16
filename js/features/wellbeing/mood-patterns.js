// Apresentações de sintomas, alertas, humor e padrões por fase do ciclo.
// Dependências de vLibPh: S, cDay, fasePh, PH.
let alOpen=null;
const MOOD=[['😣','Mal'],['😕','Meio pra baixo'],['😐','Normal'],['🙂','Bem'],['😄','Ótimo']];
function ckStreak(){let n=0,d=today();if(!S.ck[iso(d)])d=addD(d,-1);while(S.ck[iso(d)]){n++;d=addD(d,-1)}return n}
function vCk(){const k=iso(today()),v=S.ck[k];
if(S.role==='ela'){const st=ckStreak();return `<div class="box"><h2>Como você está hoje?</h2><div class="seg ck">${MOOD.map((m,i)=>`<button aria-pressed="${v===i+1}" data-ck="${i+1}" aria-label="${m[1]}">${m[0]}</button>`).join('')}</div><p class="sub" style="margin:8px 0 0">${v?'Registrado: '+MOOD[v-1][1]+'. Toque em outro para trocar.':'Um toque já conta para os Padrões.'}${st>1?' 🔥 '+st+' dias seguidos.':''}</p></div>`}
if(S.role==='ele'&&v)return `<div class="box"><h2>Humor de hoje ${S.her?'de '+esc(S.her):'dela'}</h2><p style="margin:0;font-size:22px">${MOOD[v-1][0]} <span style="font-size:15px">${MOOD[v-1][1]}</span></p></div>`;return ''}
function vHum(){const pts=[];Object.entries(S.ck).forEach(([d,v])=>{const c=cDay(d);if(c)pts.push({v,ph:fasePh(c.n,c.L)})});
const P=PH.map((n,i)=>{const l=pts.filter(x=>x.ph===i);return{n,t:l.length,a:l.length?l.reduce((z,x)=>z+x.v,0)/l.length:0}}),fm=x=>x.toFixed(1).replace('.',',');
if(!Object.keys(S.ck).length)return `<h2 style="margin-top:22px">Humor do dia</h2><div class="empty">Quando ela fizer o check-in diário na tela Hoje, o humor por fase aparece aqui.</div>`;
const dias=[...Array(14)].map((_,i)=>iso(addD(today(),-13+i))),ins=[],ok=P.filter(x=>x.t>=2);
if(pts.length<7)ins.push('Ainda são poucos dias ('+pts.length+'). Com uns 15 dias de check-in o padrão fica mais claro.');
if(pts.length>=7&&ok.length>=2){const lo=ok.reduce((a,b)=>b.a<a.a?b:a),hi=ok.reduce((a,b)=>b.a>a.a?b:a);if(hi.a-lo.a>=.5){ins.push('😕 O humor costuma ser mais baixo na fase '+lo.n+' (média '+fm(lo.a)+' de 5).');ins.push('😄 E mais alto na fase '+hi.n+' (média '+fm(hi.a)+' de 5).')}else ins.push('O humor está parecido em todas as fases até agora.')}
return `<h2 style="margin-top:22px">Humor do dia</h2><div class="box"><p class="sub" style="margin:0 0 4px">Últimos 14 dias</p><div style="display:flex">${dias.map(d=>`<span style="flex:1;text-align:center;font-size:15px;opacity:${S.ck[d]?1:.3}">${S.ck[d]?MOOD[S.ck[d]-1][0]:'·'}</span>`).join('')}</div><p class="sub" style="margin:12px 0 4px">Média por fase (de 1 a 5)</p>${P.map(x=>`<div class="pr" style="grid-template-columns:96px 1fr 34px"><span class="pn">${x.n}</span><div class="pb">${x.t?`<i style="width:${x.a/5*100}%;background:${x.a<2.5?'#d93a4b':x.a<3.5?'var(--lil)':'var(--sage)'}"></i>`:''}</div><b style="font-size:12px">${x.t?fm(x.a):'–'}</b></div>`).join('')}${ins.map(x=>`<p style="margin:8px 0 0">${esc(x)}</p>`).join('')}</div>`}
function insG(pts){const L=[];if(pts.length<5)L.push('Ainda são poucos registros ('+pts.length+'). Os padrões ficam mais confiáveis com 2 ou 3 ciclos de alertas.');
if(pts.length>=3){const c=PH.map((n,i)=>pts.filter(x=>x.ph===i).length),m=Math.max(...c);L.push('📍 A fase com mais sintomas é '+PH[c.indexOf(m)]+' ('+m+' de '+pts.length+', '+Math.round(m/pts.length*100)+'%).')}
const pk=peak(pts);if(pk)L.push(pk.t==='tpm'?'🔴 Os sintomas fortes costumam vir '+(pk.k===0?'nos 2 dias antes da menstruação':'entre '+(pk.k+1)+' e '+(pk.k+2)+' dias antes da menstruação')+' ('+pk.best+' de '+pk.tot+' vezes).':'🔴 Os sintomas fortes costumam vir nos 2 primeiros dias da menstruação ('+pk.best+' de '+pk.tot+' vezes).');
const sy={};pts.forEach(x=>{(sy[x.s]=sy[x.s]||[]).push(x)});Object.entries(sy).filter(([z,l])=>l.length>=3).forEach(([z,l])=>{const c=PH.map((n,i)=>l.filter(x=>x.ph===i).length),m=Math.max(...c);if(m/l.length>=.5)L.push('• '+z+': '+Math.round(m/l.length*100)+'% das vezes na fase '+PH[c.indexOf(m)]+'.')});return L}
function vGra(){const pts=pat(graF),P=PH.map((n,i)=>{const l=pts.filter(x=>x.ph===i);return{n,c:[1,2,3].map(v=>l.filter(x=>x.lvl===v).length),t:l.length}}),mx=Math.max(1,...P.map(x=>x.t)),ins=insG(pts);
return `<div class="hd"><div><h1>Padrões do ciclo</h1><p class="sub">Sintomas e humor avisados, por fase do ciclo.</p></div><button class="ghost" id="sw">Trocar</button></div><div class="chips">${[['all','Tudo'],['cor','Corpo'],['hum','Humor']].map(x=>`<button class="chip" aria-pressed="${graF===x[0]}" data-gf="${x[0]}">${x[1]}</button>`).join('')}</div>`
+(pts.length?`<div class="box">${P.map(x=>`<div class="pr"><span class="pn">${x.n}</span><div class="pb">${x.c.map((v,i)=>v?`<i class="sg${i+1}" style="width:${v/mx*100}%"></i>`:'').join('')}</div><b>${x.t}</b></div>`).join('')}<div class="leg" style="margin:10px 0 0"><span><i class="sg1"></i>Leve</span><span><i class="sg2"></i>Média</span><span><i class="sg3"></i>Forte</span></div></div>`:`<div class="empty">Ainda não há alertas para montar o gráfico. Quando ela avisar sintomas na tela Como estou, os padrões aparecem aqui.</div>`)
+(ins.length?`<h2 style="margin-top:20px">O que os registros mostram</h2><div class="box">${ins.map(x=>`<p style="margin:0 0 8px">${esc(x)}</p>`).join('')}</div>`:'')
+vHum()+vLibPh()+`<p class="sub" style="margin-top:14px">Quanto mais ciclos registrados, mais confiável. É só um padrão dos avisos dela, não um diagnóstico.</p>`}


function vSint(){return `<h1>Como estou hoje</h1><p class="sub">Toque no que você está sentindo e avise quem cuida de você.</p>
<div class="chips" id="chips">${SINT.map(s=>`<button class="chip" aria-pressed="${sel.includes(s[1])}" data-s="${s[1]}">${s[0]} ${s[1]}</button>`).join('')}</div>
<label>Intensidade</label><div class="seg" id="seg">${['Leve','Média','Forte'].map((x,i)=>`<button aria-pressed="${lvl===i+1}" data-l="${i+1}">${x}</button>`).join('')}</div>
<label for="nt">Quer dizer mais alguma coisa?</label><textarea id="nt" rows="3" placeholder="Ex.: preciso de um abraço"></textarea>
<button class="cta" id="send">Avisar meu amor 💌</button>`}
function vAl(){
const l=S.alerts,unseen=l.filter(a=>!a.seen).length;
const heading=`<div class="hd"><div><h1>${S.her?'Alertas de '+esc(S.her):'Alertas dela'}</h1><p class="sub">${S.her?'Avisos enviados por '+esc(S.her)+'.':'Avisos enviados pela sua namorada.'}</p></div>${l.length?`<span class="al-count">${unseen?unseen+' novo'+(unseen===1?'':'s'):l.length+' registro'+(l.length===1?'':'s')}</span>`:''}</div>`;
if(alOpen!==null){
const a=l[alOpen];
if(!a)alOpen=null;
else{
const level=['','Leve','Média','Forte'][a.lvl]||'Leve',g=sugAl(a);
return `<div class="hd"><div><h1>Detalhes do alerta</h1><p class="sub">${esc(a.date.split('-').reverse().join('/'))} às ${esc(a.time)}</p></div><button class="ghost" id="al-back">‹ Voltar</button></div><section class="al al-detail ${a.seen?'':'new'}"><div class="al-detail-title"><b>${a.sint.map(esc).join(', ')}</b><span class="al-level lvl-${a.lvl}">${level}</span></div><p class="sub al-date">${a.seen?'Visualizado':'Novo alerta'} · ${esc(a.date.split('-').reverse().join('/'))} às ${esc(a.time)}</p>${a.note?`<div class="al-note"><b>Mensagem dela</b><p>“${esc(a.note)}”</p></div>`:''}<div class="tip${g.urg?' urg':''}">${g.urg?'<b>🚨 Alerta forte: priorize ela hoje.</b><br>':''}${g.items.map(esc).join('<br>')}</div>${a.seen?'':`<button class="ghost al-action" data-seen="${alOpen}">Marcar como visto</button><button class="cta al-action" data-go="ide">💡 Ideias do casal</button>`}</section>`;
}
}
return heading+(l.length?`<div class="al-list">${l.map((a,i)=>`<button type="button" class="al-card ${a.seen?'':'new'}" data-alert-open="${i}" aria-label="Abrir alerta: ${esc(a.sint.join(', '))}"><span class="al-card-icon">${a.seen?'🔔':'🔴'}</span><span class="al-card-main"><b>${a.sint.map(esc).join(', ')}</b><small>${esc(a.date.split('-').reverse().join('/'))} · ${esc(a.time)}</small></span><span class="al-card-meta"><span class="al-level lvl-${a.lvl}">${['','Leve','Média','Forte'][a.lvl]||'Leve'}</span><small>${a.seen?'Visualizado':'Novo'}</small></span><span class="al-chevron" aria-hidden="true">›</span></button>`).join('')}</div>`:`<div class="empty">Nenhum alerta ainda. Quando ela avisar que não está bem, aparece aqui.</div>`);
}


function vLibPh(){if(S.adult===false)return '';if(S.role==='ele'&&S.libSh.ela===false)return '';const pts=[];Object.entries(S.lib).forEach(([d,L])=>{if(!L.ela)return;const c=cDay(d);if(c)pts.push({v:L.ela,ph:fasePh(c.n,c.L)})});if(!pts.length)return '';
const P=PH.map((n,i)=>{const l=pts.filter(x=>x.ph===i);return{n,t:l.length,a:l.length?l.reduce((z,x)=>z+x.v,0)/l.length:0}}),fm=x=>x.toFixed(1).replace('.',','),ok=P.filter(x=>x.t>=2);let ins='';
if(pts.length>=7&&ok.length>=2){const hi=ok.reduce((a,b)=>b.a>a.a?b:a);ins=`<p style="margin:8px 0 0">🔥 A libido costuma ser mais alta na fase ${hi.n} (média ${fm(hi.a)} de 5).</p>`}else ins=`<p class="sub" style="margin:8px 0 0">Ainda são poucos dias (${pts.length}). Com uns 15 dias registrados o padrão aparece.</p>`;
return `<h2 style="margin-top:22px">Libido ${S.role==='ela'?'':'dela '}por fase</h2><div class="box">${P.map(x=>`<div class="pr" style="grid-template-columns:96px 1fr 34px"><span class="pn">${x.n}</span><div class="pb">${x.t?`<i style="width:${x.a/5*100}%;background:var(--lil)"></i>`:''}</div><b style="font-size:12px">${x.t?fm(x.a):'–'}</b></div>`).join('')}${ins}</div>`}


// Registro do check-in diário de humor.
function bindMoodCheckin(){
 document.querySelectorAll('[data-ck]').forEach(b=>b.onclick=()=>{const k=iso(today()),v=+b.dataset.ck;if(S.ck[k]===v)delete S.ck[k];else S.ck[k]=v;save();render();if(S.ck[k])toast('Humor registrado '+MOOD[v-1][0])});
}
