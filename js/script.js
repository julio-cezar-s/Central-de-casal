let S=loadState();
if(!S){const d=today();d.setDate(d.getDate()-11);S={last:iso(d),cycle:28,period:5,alerts:[]}}
const save=()=>persistState(S);
initializeState(S,today,iso);
let bs=[],bm=[],bn=[],bl=1,evT='',evS='',evD='',evN='';
let tab=(()=>{try{return sessionStorage.getItem('cc-active-tab')||'hoje'}catch(e){return 'hoje'}})(),sel=[],lvl=1,calM=today(),selD=iso(today()),agT='ati',agTi='',agE='',agH='',menuOpen=false,iD='',iT='',iS='',iR=0,iTg=[],iW='',iN='',iI='',intOk=false,lkN=0,lkT=0,dTp='niv',dTn='',dD='',dR=true,ideC='fil',ideT='',ideN='',ideF='all',ideW='',graF='all',hidden=false,hdTaps=0,hdT=0,askPin=false,iniOpen=false,iniD='',ob=null;
const FX={est:2,doe:3,rem:2,via:2,son:1,esq:3,dia:3};
function shiftOf(a){const C=S.cycle,ovB=C-14,pre={},post={},todayIso=iso(today());
S.ev.forEach(e=>{const w=FX[e.type];if(!w||typeof e.date!=='string'||e.date>todayIso)return;const dn=Math.round((parse(e.date)-a)/DAY);if(dn<0||dn>=C+10)return;(dn+1<=ovB?pre:post)[e.type]=w});
Object.keys(pre).forEach(k=>delete post[k]);
const p=Math.min(10,Object.values(pre).reduce((x,y)=>x+y,0)),q=Math.min(10-p,Object.values(post).reduce((x,y)=>x+y,0));
return{pre:p,post:q,why:[...Object.keys(pre),...Object.keys(post)]}}
function cycles(upTo){const R=[];let s=parse(S.last),g=0;while(g++<80){const h=shiftOf(s),L=S.cycle+h.pre+h.post;R.push({s,L,pre:h.pre,sh:h.pre+h.post,why:h.why});s=addD(s,L);if(s>upTo)break}return R}
function info(d){const C=S.cycle,l=parse(S.last),now=today();if(d<l){const starts=[...new Set([...S.hist,S.last])].filter(x=>typeof x==='string'&&x.length===10&&iso(parse(x))===x).sort(),previous=starts.filter(x=>parse(x)<=d);if(!previous.length){const diff=Math.round((d-l)/DAY);return{n:(((diff%C)+C)%C)+1,L:C,pre:0,sh:0,why:[]}}const s=parse(previous[previous.length-1]),diff=Math.round((d-s)/DAY),next=starts.find(x=>parse(x)>s),L=next?Math.round((parse(next)-s)/DAY):C;return{n:diff+1,L,pre:0,sh:0,why:[]}}if(d<=now){const h=shiftOf(l),L=C+h.pre+h.post;return{n:Math.round((d-l)/DAY)+1,L,pre:h.pre,sh:h.pre+h.post,why:h.why}}const R=cycles(d),c=R[R.length-1];return{n:Math.round((d-c.s)/DAY)+1,L:c.L,pre:c.pre,sh:c.sh,why:c.why}}
const cd=d=>info(d).n;
function vIntG(){return S.pin&&!intOk?vLock():vInt()}
function vLock(){return `<div style="padding-top:6vh;text-align:center"><div style="font-size:56px">🔒</div><h1>Intimidade</h1><p class="sub">Digite o PIN para abrir.</p><input type="password" id="lk" inputmode="numeric" autocomplete="off" maxlength="6" placeholder="PIN" style="text-align:center;font-size:24px;letter-spacing:.4em;max-width:220px"><br><button class="cta" id="lkgo" style="max-width:220px">Abrir</button><p style="margin-top:18px"><button class="ghost" id="lkfg">Esqueci o PIN</button></p></div>`}
function vPin(){return `<h2 style="margin-top:26px">🔒 Proteção por PIN</h2>`+(S.pin?`<p class="sub" style="margin-top:0">Esta aba pede o PIN toda vez que você entra, sai do app ou troca de tela.</p><div class="row" style="flex-wrap:nowrap"><button class="ghost" id="plock" style="flex:1;padding:12px">Trancar agora</button><button class="ghost" id="prem" style="flex:1;padding:12px">Remover PIN</button></div><label for="pn">Trocar PIN (4 a 6 números)</label><div class="row" style="flex-wrap:nowrap"><input type="password" id="pn" inputmode="numeric" maxlength="6" style="flex:1"><button class="ghost" id="pset">Salvar</button></div>`:`<p class="sub" style="margin-top:0">Defina um PIN para ninguém abrir esta aba sem você deixar.</p><label for="pn">Novo PIN (4 a 6 números)</label><div class="row" style="flex-wrap:nowrap"><input type="password" id="pn" inputmode="numeric" maxlength="6" style="flex:1"><button class="ghost" id="pset">Definir PIN</button></div>`)+`<p class="mini" style="margin-top:10px">É uma trava de privacidade contra quem pegar o celular aberto, não uma criptografia: os dados ficam no armazenamento do app.</p>`}
const INT=[['rel','💞','Relação'],['car','😘','Carinho'],['mas','💆','Massagem'],['ban','🛁','Banho juntos'],['rom','🌙','Noite romântica'],['out','✨','Outro']],ITG=['Carinhoso','Divertido','Intenso','Calmo','Novidade','Cansados','Com pressa'],RTL=['','Pode melhorar','Normal','Bom','Muito bom','Incrível'];
function vInt(){const t=today(),ed=iD||iso(t),l=[...S.int].sort((a,b)=>b.date.localeCompare(a.date)||b.id-a.id),mes=l.filter(x=>x.date.slice(0,7)===iso(t).slice(0,7)).length,rs=l.filter(x=>x.r),avg=rs.length?(rs.reduce((a,x)=>a+x.r,0)/rs.length).toFixed(1).replace('.',','):'-',last=l.length?Math.round((t-parse(l[0].date))/DAY):0,hr=n=>'❤️'.repeat(n)+'🤍'.repeat(5-n),who=[S.her||'Ela',S.him||'Ele','Os dois'];
return `<div class="hd"><div><h1>Intimidade</h1><p class="sub">Registrem os momentos de vocês, avaliem e anotem ideias. Fica salvo só neste aparelho.</p></div><button class="ghost" id="sw">Trocar</button></div>`
+(l.length?`<div class="box k"><div class="kv"><span>Último momento</span><b>${last<=0?'Hoje':last===1?'Ontem':'Há '+last+' dias'}</b></div><div class="kv"><span>Neste mês</span><b>${mes}</b></div><div class="kv"><span>Nota média</span><b>${avg}${rs.length?' ❤️':''}</b></div></div>`:'')
+vLib7()+`<label for="xd">Dia</label><input type="date" id="xd" value="${ed}" max="${iso(t)}"><label>Que momento foi?</label><div class="chips">${INT.map(x=>`<button class="chip" aria-pressed="${iT===x[0]}" data-xt="${x[0]}">${x[1]} ${x[2]}</button>`).join('')}</div>`
+(iT==='rel'?`<label>Proteção</label><div class="seg wrap">${SUBS.sex.map(s=>`<button aria-pressed="${iS===s}" data-xs="${esc(s)}">${esc(s)}</button>`).join('')}</div>`:'')
+`<label>Avaliação${iR?' · '+RTL[iR]:''}</label><div class="seg">${[1,2,3,4,5].map(n=>`<button aria-pressed="${iR===n}" data-xr="${n}">${n<=iR?'❤️':'🤍'}</button>`).join('')}</div><label>Como foi?</label><div class="chips">${ITG.map(x=>`<button class="chip" aria-pressed="${iTg.includes(x)}" data-xg="${x}">${x}</button>`).join('')}</div><label>Quem começou?</label><div class="seg wrap">${who.map(x=>`<button aria-pressed="${iW===x}" data-xw="${esc(x)}">${esc(x)}</button>`).join('')}</div><label for="xn">Descrição</label><textarea id="xn" rows="3" placeholder="Como foi, o que mais gostaram...">${esc(iN)}</textarea><label for="xi">Ideias para a próxima vez</label><textarea id="xi" rows="2" placeholder="Opcional">${esc(iI)}</textarea><button class="cta" id="xsave">Salvar momento 💞</button><h2 style="margin-top:22px">Momentos registrados</h2>`
+(l.length?l.map(x=>{const T=INT.find(y=>y[0]===x.t)||['','','Momento'],inf=[x.t==='rel'&&x.sub?x.sub:'',x.who?'Começou: '+x.who:'',...(x.tags||[])].filter(Boolean).map(esc).join(' · ');return `<div class="al"><b>${T[1]} ${T[2]}</b> · ${fd(x.date)}${x.r?`<br>${hr(x.r)} <small>${RTL[x.r]}</small>`:''}${inf?`<br><small>${inf}</small>`:''}${x.note?`<p style="margin:6px 0 0">“${esc(x.note)}”</p>`:''}${x.idea?`<div class="tip">💡 Próxima vez: ${esc(x.idea)}</div>`:''}<p style="margin:8px 0 0"><button class="ghost" data-xx="${x.id}">Excluir</button></p></div>`}).join(''):`<div class="empty">Nenhum momento registrado ainda.</div>`)+vPin()}
const AGT=[['ati','🎯','Atividade'],['tar','✅','Tarefa'],['via','✈️','Viagem']];
const agOn=s=>S.ag.filter(x=>x.date<=s&&(x.end||x.date)>=s).sort((a,b)=>(a.h||'99').localeCompare(b.h||'99'));
const SUGC=[[['Cólica','Cansaço'],'Assuma a casa hoje: faça a janta, cuide da louça e deixe ela descansar.'],[['Estresse','Irritação'],'Evite discussões e assuntos pesados agora. Escute mais do que fala.'],[['Desejo de doce','Choro fácil'],'Chocolate ou sorvete junto com um abraço longo ajudam muito.'],[['Dor de cabeça','Estresse'],'Diminua luz e barulho, ofereça água e uma massagem leve na nuca.'],[['Cólica','Inchaço'],'Chá quente, comida leve e roupa confortável. Sem comentários sobre o corpo.']];
function sugAl(a){const t=today(),hoje=a.date===iso(t),A=a.sint,H=[],C=[],G=[],D=[],X=[],urg=a.lvl===3;
const rep=S.alerts.filter(x=>x!==a&&x.lvl>=2&&x.sint.some(z=>A.includes(z))&&parse(x.date)<=parse(a.date)&&Math.round((parse(a.date)-parse(x.date))/DAY)<=7).length;
if(a.lvl>=2&&rep>=2)H.push('🩺 Esse sintoma vem se repetindo nesta semana. Sugira, com carinho, procurar um médico.');
else if(urg&&(A.includes('Cólica')||A.includes('Dor de cabeça')))H.push('🩺 Se a dor for muito forte ou não passar, sugira atendimento médico.');
SUGC.forEach(c=>{if(c[0].every(x=>A.includes(x)))C.push('✨ '+c[1])});
if(hoje&&a.lvl>=2){const ag=S.ag.filter(x=>!x.done&&x.t!=='via'&&x.date<=a.date&&(x.end||x.date)>=a.date);if(ag.length)G.push('📅 Hoje tem: '+ag.slice(0,2).map(x=>x.ti).join(', ')+'. Vale remarcar ou facilitar.')}
A.slice(0,3).forEach(x=>{if(DICA[x])D.push('💡 '+DICA[x])});
if(hoje&&S.ck[iso(t)]&&S.ck[iso(t)]<=2)X.push('😕 Ela marcou humor baixo hoje: seja ainda mais paciente e carinhoso.');
if(hoje&&+a.time.slice(0,2)>=19)X.push('🌙 Já é noite: ambiente calmo, jantar leve e um chá.');
const I=info(parse(a.date)),n=I.n;if(n<=S.period)X.push('🩸 Ela está nos dias da menstruação (dia '+n+'), então isso é esperado.');else if(n>I.L-7)X.push('🌀 Faltam poucos dias para a menstruação: a TPM costuma explicar boa parte disso.');
const P=[],pa=pat('all'),cc=cDay(a.date);if(cc)for(const z of A){const m=pa.filter(x=>x.s===z);if(m.length>=4){const ph=fasePh(cc.n,cc.L),same=m.filter(x=>x.ph===ph).length;if(same/m.length>=.5){P.push('📊 É um padrão: '+z.toLowerCase()+' costuma vir na fase '+PH[ph].toLowerCase()+' ('+same+' de '+m.length+' vezes).');break}}}
return{urg,items:[...new Set([...H,...P,...C,...G,...D,...X])].slice(0,5)}}
function sugMe(e){const L=[],A=e.sint,M=e.mot,t=parse(e.date);
if(e.lvl===3&&A.length)L.push('🚨 Ele marcou algo forte ('+A.join(', ')+'). Mande mensagem ou ligue agora e pergunte o que ele precisa.');
if(A.includes('Tristeza')&&e.lvl>=2)L.push('💙 Ele pode estar para baixo: escute sem julgar e, se durar vários dias, sugira conversar com alguém de confiança ou um profissional.');
if((A.includes('Estresse')||A.includes('Ansiedade'))&&M.includes('Trabalho'))L.push('💼 Dia pesado de trabalho: pergunte como foi e dê um tempo para ele desacelerar.');
if(M.includes('Dinheiro'))L.push('💰 Preocupação com dinheiro: ouça e pensem juntos num plano simples, sem cobrança.');
if(A.includes('Sono ruim')||A.includes('Cansaço')||M.includes('Sono'))L.push('😴 Deixe ele descansar e evite tarefas extras pesadas hoje.');
if(A.some(x=>x.startsWith('Dor')))L.push('🧴 Ofereça uma massagem ou compressa morna e lembre dele de beber água.');
if(A.includes('Irritação'))L.push('🕊️ Evite discutir agora e retome o assunto quando ele estiver mais calmo.');
const rec=S.me.filter(x=>x!==e&&x.lvl>=2&&parse(x.date)<=t&&Math.round((t-parse(x.date))/DAY)<=7&&x.sint.some(z=>A.includes(z))).length;
if(e.lvl>=2&&rec>=2)L.push('📈 Isso se repete nesta semana. Que tal planejar algo tranquilo juntos? Veja as Ideias do casal.');
e.need.forEach(n=>{const x=NEC.find(y=>y[1]===n);if(x)L.push(x[0]+' '+x[2])});
return [...new Set(L)].slice(0,4)}
function vSugHoje(){const lb=['','leve','média','forte'];
if(S.role==='ele'){const un=S.alerts.filter(a=>!a.seen).sort((a,b)=>b.lvl-a.lvl)[0];
if(un){const g=sugAl(un);return `<div class="box"><h2>${g.urg?'🚨':'💡'} Sugestão agora</h2><p style="margin:0 0 8px"><small>Alerta${S.her?' de '+esc(S.her):' dela'}: ${un.sint.map(esc).join(', ')} (${lb[un.lvl]})</small></p>${g.items.slice(0,3).map(x=>`<p style="margin:0 0 6px">${esc(x)}</p>`).join('')}<button class="ghost" data-t="al">Ver alerta completo</button></div>`}
const I=info(today()),n=I.n,f=I.L-n,pkx=peakNow(n,f),mdx=(S.ck[iso(today())]||9)<=2?['😕 Ela marcou humor baixo hoje. Mande uma mensagem carinhosa e pergunte se ela quer companhia ou espaço.']:[],L0=n<=S.period?['Ofereça bolsa de água quente e um chá sem ela precisar pedir.','Tire tarefas das costas dela hoje.']:f-band().w<=5?['A TPM está chegando: deixe chocolate em casa.','Tenha paciência extra e evite discussões pesadas nos próximos dias.','Planeje algo tranquilo para vocês dois.']:[],L=[...mdx,...L0,...pkx];
return L.length?`<div class="box"><h2>💡 Dica do dia</h2>${L.map(x=>`<p style="margin:0 0 6px">${esc(x)}</p>`).join('')}<button class="ghost" data-go="ide">💡 Ideias do casal</button></div>`:''}
if(S.role==='ela'){const un=S.me.filter(e=>!e.seen).sort((a,b)=>b.lvl-a.lvl)[0];if(un){const g=sugMe(un);return `<div class="box"><h2>💙 ${S.him?esc(S.him)+' registrou':'Ele registrou'} como está</h2>${un.sint.length?`<p style="margin:0 0 8px"><small>${un.sint.map(esc).join(', ')} (${lb[un.lvl]})</small></p>`:''}${g.slice(0,3).map(x=>`<p style="margin:0 0 6px">${esc(x)}</p>`).join('')}<button class="ghost" data-t="dele">Ver registro completo</button></div>`}}
return ''}

const MS=[7,30,50,100,150,200,300,365,500,730,1000,1500,2000,2500,3000],dDias=()=>Math.max(0,Math.round((today()-parse(S.since))/DAY));
function vDias(){const d=dDias(),m=MS.find(x=>x>d),yr=d>0&&d%365===0;
return `<div class="dias">💞 ${d===0?'Começamos hoje!':'Acompanhando juntos há '+d+(d===1?' dia':' dias')}</div>`+(MS.includes(d)||yr?`<div class="mini" style="margin:-4px 0 8px;font-weight:700">🎉 ${yr?(d/365)+(d===365?' ano':' anos')+' juntos!':d+' dias juntos!'}</div>`:(m?`<div class="mini" style="margin:-4px 0 8px">Próximo marco: ${m} dias (faltam ${m-d})</div>`:''))}
function vSince(){return `<h2 style="margin-top:26px">💞 Contagem de dias</h2><p class="sub" style="margin-top:0">Hoje: ${dDias()} ${dDias()===1?'dia':'dias'} acompanhando juntos. Ajuste a data de início se quiser.</p><label for="dsn">Início da contagem</label><input type="date" id="dsn" value="${S.since}" max="${iso(today())}">`}
const VER='2026.12.14-c';
function showErr(m){showAppError(m,VER,esc,toast)}
function vVer(){return versionInfoMarkup(VER,esc)}

function syncAutoCycle(){if(!S.auto)return;const st=stats();if(st.n>=2)S.cycle=Math.min(40,Math.max(21,st.avg))}
function setStart(d){const t=iso(today());if(!d||d>t)return 'inv';if(d===S.last||S.hist.includes(d))return 'dup';
if(d>S.last){if(!S.hist.includes(S.last))S.hist.push(S.last);S.last=d}
else S.hist.push(d);
syncAutoCycle();save();return 'ok'}
function vDlg(){if(!iniOpen)return '';const t=iso(today()),dq=n=>iso(addD(today(),-n)),d=iniD||t,diff=Math.round((parse(t)-parse(d))/DAY),
hint=d>S.last?(Math.round((parse(d)-parse(S.last))/DAY)<15?'⚠️ Faz menos de 15 dias do último início ('+fd(S.last)+'). Confira a data.':'Novo ciclo a partir de '+fd(d)+(diff>0?' (há '+diff+(diff===1?' dia':' dias')+')':' (hoje)')+'.'):d===S.last?'Esse início já está registrado.':'Essa data é anterior ao último início ('+fd(S.last)+'): será salva como um ciclo passado.';
return `<div class="ov" id="dov"></div><div class="sheet" role="dialog" aria-label="Início da menstruação"><div class="grip"></div><h2 style="margin:0 0 4px">Quando a menstruação começou?</h2><p class="sub" style="margin:0 0 12px">Escolha o primeiro dia. Pode ser um dia que já passou.</p><div class="chips">${[['Hoje',0],['Ontem',1],['Anteontem',2]].map(x=>`<button class="chip" aria-pressed="${d===dq(x[1])}" data-dq="${x[1]}">${x[0]}</button>`).join('')}</div><label for="dsd">Ou escolha no calendário</label><input type="date" id="dsd" value="${d}" max="${t}"><p class="mini" style="margin:8px 0 12px">${hint}</p><button class="cta" id="dok">Confirmar início</button><button class="ghost" id="dcan" style="width:100%;margin-top:8px;padding:12px">Cancelar</button></div>`}
function drawDlg(){const e=document.getElementById('dlg');if(e)e.innerHTML=vDlg()}
function vReconf(){return `<h2 style="margin-top:26px">👤 Este aparelho</h2><p class="sub" style="margin-top:0">${esc(S.name||'')}${S.age?', '+esc(S.age)+' anos':''} · ${S.role==='ela'?'registrando':'acompanhando'}. A área de cada um fica separada.</p>${S.pin?'<label for="rcp">PIN para refazer a configuração</label><input type="password" id="rcp" inputmode="numeric" maxlength="6" autocomplete="off">':''}<button class="ghost" id="rcfg" style="margin-top:12px;width:100%;padding:12px">Refazer a configuração inicial</button><p class="mini" style="margin:6px 0 0">Seus registros são mantidos. Só muda quem usa este aparelho.${S.pin?'':' Defina um PIN na aba Intimidade para proteger esta opção.'}</p>`}
function rtOf(){return (RT[S.role]||[]).filter(x=>x!=='int'||S.adult!==false)}
const LIB=[['🧊','Sem vontade hoje'],['🌤️','Baixa'],['🙂','Média'],['🔥','Alta'],['💥','Muito alta']];
function vLib(){if(S.role!=='ela'&&S.role!=='ele')return '';if(S.adult===false)return '';const me=S.role,o=me==='ela'?'ele':'ela',k=iso(today()),L=S.lib[k]||{},mine=L[me],th=L[o],sh=S.libSh[o]!==false,pill=v=>v?LIB[v-1][0]+' '+LIB[v-1][1]:'—';let msg='';
if(mine&&th&&sh){if(mine>=4&&th>=4)msg='🔥 Os dois estão com vontade hoje.';else if(mine===1||th===1)msg='💛 Alguém está sem vontade hoje: carinho e respeito primeiro.';else if((mine>=4&&th<=3)||(th>=4&&mine<=3))msg='💬 Vale conversar e criar um clima gostoso, sem pressão.'}
return `<div class="box"><h2>Libido de hoje</h2><div class="seg ck">${LIB.map((m,i)=>`<button aria-pressed="${mine===i+1}" data-lb="${i+1}" aria-label="${m[1]}">${m[0]}</button>`).join('')}</div><p class="sub" style="margin:8px 0 0">${mine?'Você: '+pill(mine)+'. Toque em outro para trocar.':'Toque para registrar como você está hoje.'}</p><div class="kv" style="margin-top:10px"><span>${esc(nmR(o))}</span><b>${!sh?'prefere não mostrar':th?pill(th):'ainda não registrou'}</b></div>${msg?`<p style="margin:8px 0 0">${msg}</p>`:''}<label style="display:flex;gap:10px;align-items:center;margin-top:12px;font-size:13px"><input type="checkbox" id="lsh" style="width:auto" ${S.libSh[me]!==false?'checked':''}>Mostrar o meu para ${esc(nmR(o))}</label></div>`}
function vLib7(){const days=[...Array(7)].map((_,i)=>iso(addD(today(),-6+i))),row=(r,lab)=>(r!==S.role&&S.libSh[r]===false)?'':`<div style="display:flex;align-items:center;gap:6px;margin:4px 0"><span class="mini" style="width:64px">${esc(lab)}</span>${days.map(d=>{const v=(S.lib[d]||{})[r];return `<span style="flex:1;text-align:center;font-size:18px;opacity:${v?1:.25}" title="${fd(d)}">${v?LIB[v-1][0]:'·'}</span>`}).join('')}</div>`;
return `<h2 style="margin-top:22px">Libido nos últimos 7 dias</h2><div class="box">${row('ela',nmR('ela'))}${row('ele',nmR('ele'))}</div>`}
function vLibPh(){if(S.adult===false)return '';if(S.role==='ele'&&S.libSh.ela===false)return '';const pts=[];Object.entries(S.lib).forEach(([d,L])=>{if(!L.ela)return;const c=cDay(d);if(c)pts.push({v:L.ela,ph:fasePh(c.n,c.L)})});if(!pts.length)return '';
const P=PH.map((n,i)=>{const l=pts.filter(x=>x.ph===i);return{n,t:l.length,a:l.length?l.reduce((z,x)=>z+x.v,0)/l.length:0}}),fm=x=>x.toFixed(1).replace('.',','),ok=P.filter(x=>x.t>=2);let ins='';
if(pts.length>=7&&ok.length>=2){const hi=ok.reduce((a,b)=>b.a>a.a?b:a);ins=`<p style="margin:8px 0 0">🔥 A libido costuma ser mais alta na fase ${hi.n} (média ${fm(hi.a)} de 5).</p>`}else ins=`<p class="sub" style="margin:8px 0 0">Ainda são poucos dias (${pts.length}). Com uns 15 dias registrados o padrão aparece.</p>`;
return `<h2 style="margin-top:22px">Libido ${S.role==='ela'?'':'dela '}por fase</h2><div class="box">${P.map(x=>`<div class="pr" style="grid-template-columns:96px 1fr 34px"><span class="pn">${x.n}</span><div class="pb">${x.t?`<i style="width:${x.a/5*100}%;background:var(--lil)"></i>`:''}</div><b style="font-size:12px">${x.t?fm(x.a):'–'}</b></div>`).join('')}${ins}</div>`}
const dName=()=>((S.dis&&S.dis.name)||'').trim()||'Nosso Ciclo';
const vDsc=()=>`<div class="dsc"><h1 id="dscT">${esc(((S.dis&&S.dis.name)||'').trim()||'Notas')}</h1><p>Nenhuma nota.</p>${askPin?'<input type="password" id="dpin" inputmode="numeric" maxlength="6" autocomplete="off" aria-label="PIN" style="margin-top:28px;width:120px;padding:8px;border:1px solid #ccc;border-radius:8px;background:#fff;color:#222;text-align:center;font-size:20px">':''}</div>`;
function drawDsc(){const d=document.getElementById('dsc');if(!d)return;d.innerHTML=hidden?vDsc():(S.role&&S.setup&&S.dis.fab!==false?'<button class="fab" id="fab" aria-label="Esconder agora">🙈</button>':'');['app','nav','mnu'].forEach(i=>{const e=i==='nav'?document.querySelector('nav'):document.getElementById(i);if(e&&e.toggleAttribute)e.toggleAttribute('inert',hidden)});document.title=dName()}
function vDis(){const D=S.dis,c=(i,v,t)=>`<label style="display:flex;gap:10px;align-items:center;margin-top:14px"><input type="checkbox" id="${i}" style="width:auto" ${v?'checked':''}>${t}</label>`;
return `<h2 style="margin-top:26px">🙈 Modo discreto</h2><p class="sub" style="margin-top:0">Esconde o app na hora com uma tela neutra de “notas”. Para voltar, toque 3 vezes no título${S.pin?' e digite o PIN':'. Defina um PIN na aba Intimidade para também pedir senha'}.</p>${c('dfab',D.fab!==false,'Mostrar o botão 🙈 nas telas')}${c('dauto',D.auto,'Esconder ao abrir e ao sair do app')}${c('dnt',D.nt,'Notificações discretas (sem mostrar o conteúdo)')}<label for="dnm">Nome do app (opcional)</label><input id="dnm" maxlength="20" value="${esc(D.name||'')}" placeholder="Ex.: Notas"><p class="mini" style="margin:6px 0 0">Aparece na aba, nos títulos, nas notificações e na tela neutra.</p><button class="ghost" id="dnow" style="margin-top:14px;width:100%;padding:12px">🙈 Esconder agora</button>`}
const RECP={ela:['💕 Tô pensando em você','🤗 Preciso de um abraço','🍫 Bateu vontade de chocolate','😴 Hoje preciso de colo e sossego','📞 Pode me ligar?','🌙 Boa noite, amor'],ele:['💕 Tô pensando em você','🤗 Quer um abraço?','☕ Vamos tomar um café?','🛒 Vou ao mercado, quer algo?','📞 Posso te ligar?','🌙 Boa noite, amor']};
const nmR=r=>r==='ela'?(S.her||'Ela'):(S.him||'Ele');
function vRec(){if(S.role!=='ela'&&S.role!=='ele')return '';const me=S.role,o=me==='ela'?'ele':'ela',un=S.rec.filter(x=>x.from===o&&!x.seen),sent=S.rec.filter(x=>x.from===me).slice(-3).reverse();
return (un.length?`<div class="box"><h2>💌 ${un.length===1?'Recado':'Recados'} de ${esc(nmR(o))}</h2>${un.map(x=>`<div class="al ag-ide"><b>${esc(x.txt)}</b> <small>· ${esc(x.time)}</small><p style="margin:8px 0 0"><button class="ghost" data-rv="${x.id}">Visto ✓</button></p></div>`).join('')}</div>`:'')
+`<details class="box"><summary style="cursor:pointer;font-weight:700">💌 Mandar um recado</summary><div class="chips" style="margin-top:10px">${RECP[me].map((t,i)=>`<button class="chip" data-rs="${i}">${esc(t)}</button>`).join('')}</div><label for="rcin">Ou escreva o seu</label><div class="row" style="flex-wrap:nowrap"><input id="rcin" maxlength="80" placeholder="Ex.: Saudade de você" style="flex:1"><button class="ghost" id="rsend">Enviar</button></div>${sent.length?`<p class="sub" style="margin:12px 0 4px">Enviados (toque para desfazer):</p><div class="chips">${sent.map(x=>`<button class="chip" data-ru="${x.id}">${esc(x.txt)} ✕${x.seen?' · visto':''}</button>`).join('')}</div>`:''}</details>`}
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
const PH=['Menstruação','Folicular','Meio do ciclo','Lútea','TPM'],SGRP={cor:['Dor de cabeça','Cólica','Cansaço','Inchaço'],hum:['Estresse','Irritação','Choro fácil','Desejo de doce']};
function cDay(d){const st=[...new Set([...S.hist,S.last])].sort();let i=-1;for(let k=0;k<st.length;k++)if(st[k]<=d)i=k;if(i<0)return null;const n=Math.round((parse(d)-parse(st[i]))/DAY)+1,L=i<st.length-1?Math.round((parse(st[i+1])-parse(st[i]))/DAY):S.cycle;if(L<15||L>60||n>L+3)return null;return{n:Math.min(n,L),L}}
function fasePh(n,L){const ov=L-14;if(n<=S.period)return 0;if(n>L-7)return 4;if(n>=ov-5&&n<=ov+1)return 2;return n<ov-5?1:3}
function pat(g){const keys=g==='cor'?SGRP.cor:g==='hum'?SGRP.hum:[...SGRP.cor,...SGRP.hum],pts=[];S.alerts.forEach(a=>{const c=cDay(a.date);if(!c)return;a.sint.forEach(z=>{if(keys.includes(z))pts.push({s:z,n:c.n,L:c.L,lvl:a.lvl,ph:fasePh(c.n,c.L),back:c.L-c.n})})});return pts}
function peak(pts){const f=pts.filter(x=>x.lvl===3);if(f.length<3)return null;const cnt={};f.forEach(x=>{cnt[x.back]=(cnt[x.back]||0)+1});let best=0,bk=0;for(let k=0;k<=12;k++){const v=(cnt[k]||0)+(cnt[k+1]||0);if(v>best){best=v;bk=k}}
if(best>=3&&best/f.length>=.5)return{t:'tpm',k:bk,best,tot:f.length};const ini=f.filter(x=>x.n<=2).length;if(ini>=3&&ini/f.length>=.5)return{t:'ini',best:ini,tot:f.length};return null}
const peakNow=(n,f)=>{const pk=peak(pat('all'));return pk&&((pk.t==='tpm'&&f>=pk.k-1&&f<=pk.k+1)||(pk.t==='ini'&&n<=2))?['📊 Pelos registros dela, os sintomas fortes costumam vir por volta de agora. Fique atento e antecipe o cuidado.']:[]};
function insG(pts){const L=[];if(pts.length<5)L.push('Ainda são poucos registros ('+pts.length+'). Os padrões ficam mais confiáveis com 2 ou 3 ciclos de alertas.');
if(pts.length>=3){const c=PH.map((n,i)=>pts.filter(x=>x.ph===i).length),m=Math.max(...c);L.push('📍 A fase com mais sintomas é '+PH[c.indexOf(m)]+' ('+m+' de '+pts.length+', '+Math.round(m/pts.length*100)+'%).')}
const pk=peak(pts);if(pk)L.push(pk.t==='tpm'?'🔴 Os sintomas fortes costumam vir '+(pk.k===0?'nos 2 dias antes da menstruação':'entre '+(pk.k+1)+' e '+(pk.k+2)+' dias antes da menstruação')+' ('+pk.best+' de '+pk.tot+' vezes).':'🔴 Os sintomas fortes costumam vir nos 2 primeiros dias da menstruação ('+pk.best+' de '+pk.tot+' vezes).');
const sy={};pts.forEach(x=>{(sy[x.s]=sy[x.s]||[]).push(x)});Object.entries(sy).filter(([z,l])=>l.length>=3).forEach(([z,l])=>{const c=PH.map((n,i)=>l.filter(x=>x.ph===i).length),m=Math.max(...c);if(m/l.length>=.5)L.push('• '+z+': '+Math.round(m/l.length*100)+'% das vezes na fase '+PH[c.indexOf(m)]+'.')});return L}
function vGra(){const pts=pat(graF),P=PH.map((n,i)=>{const l=pts.filter(x=>x.ph===i);return{n,c:[1,2,3].map(v=>l.filter(x=>x.lvl===v).length),t:l.length}}),mx=Math.max(1,...P.map(x=>x.t)),ins=insG(pts);
return `<div class="hd"><div><h1>Padrões do ciclo</h1><p class="sub">Sintomas e humor avisados, por fase do ciclo.</p></div><button class="ghost" id="sw">Trocar</button></div><div class="chips">${[['all','Tudo'],['cor','Corpo'],['hum','Humor']].map(x=>`<button class="chip" aria-pressed="${graF===x[0]}" data-gf="${x[0]}">${x[1]}</button>`).join('')}</div>`
+(pts.length?`<div class="box">${P.map(x=>`<div class="pr"><span class="pn">${x.n}</span><div class="pb">${x.c.map((v,i)=>v?`<i class="sg${i+1}" style="width:${v/mx*100}%"></i>`:'').join('')}</div><b>${x.t}</b></div>`).join('')}<div class="leg" style="margin:10px 0 0"><span><i class="sg1"></i>Leve</span><span><i class="sg2"></i>Média</span><span><i class="sg3"></i>Forte</span></div></div>`:`<div class="empty">Ainda não há alertas para montar o gráfico. Quando ela avisar sintomas na tela Como estou, os padrões aparecem aqui.</div>`)
+(ins.length?`<h2 style="margin-top:20px">O que os registros mostram</h2><div class="box">${ins.map(x=>`<p style="margin:0 0 8px">${esc(x)}</p>`).join('')}</div>`:'')
+vHum()+vLibPh()+`<p class="sub" style="margin-top:14px">Quanto mais ciclos registrados, mais confiável. É só um padrão dos avisos dela, não um diagnóstico.</p>`}
const IDC=[['fil','🎬','Filme ou série'],['lug','📍','Lugar'],['pre','🎁','Presente'],['com','🍽️','Comida'],['out','✨','Outro']];
function vIde(){const who=[S.her||'Ela',S.him||'Ele','Os dois'],all=S.ideas,l=all.filter(x=>ideF==='all'||x.c===ideF),pen=l.filter(x=>!x.done),dn=l.filter(x=>x.done),pl={fil:'Ex.: Comédia romântica',lug:'Ex.: Cachoeira',pre:'Ex.: Perfume',com:'Ex.: Rodízio de pizza',out:'Ex.: Fazer um piquenique'}[ideC];
const card=x=>{const C=IDC.find(y=>y[0]===x.c)||IDC[4];return `<div class="al ag-ide${x.done?' dn':''}"><b>${C[1]} ${esc(x.ti)}</b>${x.who?` <small>· ${esc(x.who)}</small>`:''}${x.note?`<p style="margin:6px 0 0">${esc(x.note)}</p>`:''}<p style="margin:8px 0 0;display:flex;gap:8px;flex-wrap:wrap">${x.done?'':`<button class="ghost" data-ida="${x.id}">📅 Agendar</button>`}<button class="ghost" data-idd="${x.id}">${x.done?'Reabrir':'Já fizemos ✓'}</button><button class="ghost" data-idx="${x.id}">Excluir</button></p></div>`};
return `<div class="hd"><div><h1>Ideias do casal</h1><p class="sub">Filmes, lugares, presentes e programas para fazer depois.</p></div><button class="ghost" id="sw">Trocar</button></div>`
+`<div class="chips">${IDC.map(y=>`<button class="chip" aria-pressed="${ideC===y[0]}" data-idc="${y[0]}">${y[1]} ${y[2]}</button>`).join('')}</div><label for="iti">Qual é a ideia?</label><input id="iti" maxlength="60" value="${esc(ideT)}" placeholder="${pl}"><label for="ino">Observação (opcional)</label><input id="ino" maxlength="120" value="${esc(ideN)}" placeholder="Link, preço, onde fica..."><label>Quem sugeriu? (opcional)</label><div class="seg wrap">${who.map(x=>`<button aria-pressed="${ideW===x}" data-idw="${esc(x)}">${esc(x)}</button>`).join('')}</div><button class="cta" id="isave">Adicionar à lista</button>`
+`<h2 style="margin-top:22px">Lista</h2><div class="chips"><button class="chip" aria-pressed="${ideF==='all'}" data-idf="all">Todas (${all.length})</button>${IDC.map(y=>`<button class="chip" aria-pressed="${ideF===y[0]}" data-idf="${y[0]}">${y[1]} ${all.filter(x=>x.c===y[0]).length}</button>`).join('')}</div>`
+(pen.length?pen.map(card).join(''):`<div class="empty">Nenhuma ideia ${ideF==='all'?'ainda':'nesta categoria'}.</div>`)
+(dn.length?`<h2 style="margin-top:22px">Já feitas ✓</h2>`+dn.map(card).join(''):'')}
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
return `<h2 style="margin-top:26px">Datas especiais</h2>`+(l.length?l.map(({x,c})=>{const a=c?dtAge(x,c):'';return `<div class="al ag-esp"><b>${dtIc(x)} ${esc(dtTitle(x))}</b> · ${c?dtIn(Math.round((c-t)/DAY)):'já passou'}<br><small>${x.noYear?x.date.slice(8,10)+'/'+x.date.slice(5,7):fd(x.date)}${a?' · '+a:''}${x.rep||x.t==='mes'?' · repete':''}</small><p style="margin:8px 0 0"><button class="ghost" data-dtx="${x.id}">Excluir</button></p></div>`}).join(''):`<div class="empty">Nenhuma data cadastrada.</div>`)+`<div class="chips" style="margin-top:14px">${DTT.map(y=>`<button class="chip" aria-pressed="${dTp===y[0]}" data-dtt="${y[0]}">${y[1]} ${y[2]}</button>`).join('')}</div><label for="dtn">${dTp==='out'?'O que é?':'Nome'}</label><input id="dtn" maxlength="40" value="${esc(dTn)}" placeholder="${ph}"><label for="dtd">${lb}</label><input type="date" id="dtd" value="${dD}">${dTp==='out'?`<label style="display:flex;gap:10px;align-items:center;margin-top:12px"><input type="checkbox" id="dtr" style="width:auto" ${dR?'checked':''}>Repete todo ano</label>`:''}<button class="cta" id="dtsave">Salvar data</button>`}
const agMk=s=>{const ty=[...new Set(agOn(s).map(x=>x.t))];if(S.dt.some(x=>dtHit(x,s)))ty.unshift('esp');return ty.length?`<span class="gm">${ty.map(t=>`<u class="${t}"></u>`).join('')}</span>`:''};
function agLine(x){const T=AGT.find(y=>y[0]===x.t),per=x.end&&x.end!==x.date?fd(x.date)+' → '+fd(x.end):'';return `<div class="al ag-${x.t}${x.done?' dn':''}"><b>${T[1]} ${esc(x.ti)}</b>${x.h?' · '+esc(x.h):''}${per?`<br><small>${per}</small>`:''}<p style="margin:8px 0 0;display:flex;gap:8px;flex-wrap:wrap">${x.t==='tar'?`<button class="ghost" data-agd="${x.id}">${x.done?'Reabrir':'Marcar como feita'}</button>`:''}<button class="ghost" data-agx="${x.id}">Excluir</button></p></div>`}
function vAg(){const d=selD,l=agOn(d),dt=parse(d),via=agT==='via';
return `<h2 id="agp" style="margin-top:20px">${d===iso(today())?'Hoje':fmt(dt)}</h2>`+dtLines(d)+(l.length?l.map(agLine).join(''):(dtLines(d)?'':`<div class="empty">Nada marcado neste dia.</div>`))+`<h2 style="margin-top:18px">Adicionar ao calendário</h2><div class="chips">${AGT.map(x=>`<button class="chip" aria-pressed="${agT===x[0]}" data-agt="${x[0]}">${x[1]} ${x[2]}</button>`).join('')}</div><label for="agti">${via?'Destino ou nome da viagem':'O que é?'}</label><input id="agti" maxlength="60" value="${esc(agTi)}" placeholder="${via?'Ex.: Praia':'Ex.: Jantar com a família'}">${via?`<label for="agte">Volta no dia</label><input type="date" id="agte" min="${d}" value="${agE}">`:`<label for="agth">Horário (opcional)</label><input type="time" id="agth" value="${agH}" style="width:140px">`}<button class="cta" id="agsave">Adicionar em ${fmt(dt)}</button>`}
function proxAg(){const t=iso(today()),lim=iso(addD(today(),14)),l=S.ag.filter(x=>!x.done&&(x.end||x.date)>=t&&x.date<=lim).sort((a,b)=>a.date.localeCompare(b.date)||(a.h||'').localeCompare(b.h||'')).slice(0,4);
return l.length?`<div class="box"><h2>Próximos compromissos</h2>${l.map(x=>{const T=AGT.find(y=>y[0]===x.t);return `<div class="kv"><span>${T[1]} ${esc(x.ti)}</span><b>${x.date<=t?'Hoje':fd(x.date).slice(0,5)}${x.h?' '+esc(x.h):''}</b></div>`}).join('')}</div>`:''}

function stats(){const st=[...new Set([...S.hist,S.last])].sort(),L=[];for(let i=1;i<st.length;i++)L.push({a:st[i-1],b:st[i],d:Math.round((parse(st[i])-parse(st[i-1]))/DAY)});const out=L.filter(x=>x.d<15||x.d>60).length,ok=L.filter(x=>x.d>=15&&x.d<=60).slice(-6).map(x=>x.d),n=ok.length;return{L,n,out,avg:n?Math.round(ok.reduce((x,y)=>x+y,0)/n):0,min:n?Math.min(...ok):0,max:n?Math.max(...ok):0}}
function notify(t,b){deliverNotification(dName(),b,(message,duration)=>toast(message,duration),S.dis.nt)}
function checkRem(){if(!S.role||!S.setup||S.role==='eu')return;const R=S.rem,t=today(),k=iso(t),n=new Date(),hm=pad(n.getHours())+':'+pad(n.getMinutes());Object.keys(S.fired).forEach(x=>{if(!x.includes(k))delete S.fired[x]});
const go=(id,b)=>{if(S.fired[id])return;S.fired[id]=1;save();notify('Nosso Ciclo',b)};
if(R.pm){const f=Math.round((nextPeriod()-t)/DAY),b=band();if(f>=0&&f-b.w<=R.days){const msg=b.irr?'pode começar entre '+Math.max(0,f-b.w)+' e '+(f+b.w)+' dias.':f===0?'pode começar hoje, segundo a estimativa.':'pode começar em cerca de '+f+(f===1?' dia.':' dias.');go('pm'+k,cycleEstimateBasis()+' A menstruação '+msg)}}
if(R.ck&&S.role==='ela'&&hm>=(R.ct||'21:00')&&!S.ck[k])go('ck'+k,'Como foi o seu dia? Faça o check-in de humor 🙂');
if(R.pl&&S.pill&&S.role==='ela'&&hm>=R.pt&&!S.ev.some(e=>e.type==='pil'&&e.date===k))go('pl'+k,'Hora da pílula 💊');
{const d=dDias();if(d>0&&(MS.includes(d)||d%365===0))go('ms'+k,'🎉 '+(d%365===0?(d/365)+(d===365?' ano':' anos'):d+' dias')+' acompanhando juntos!')}
S.dt.forEach(x=>{const c=dtNext(x);if(!c)return;const n=Math.round((c-t)/DAY);if(n===0||n===1)go('dt'+x.id+k,(n===0?'Hoje é ':'Amanhã é ')+dtTitle(x)+' 🎉')});
S.ag.filter(x=>!x.done&&x.date<=k&&(x.end||x.date)>=k&&(!x.h||hm>=x.h)).forEach(x=>go('ag'+x.id+k,(x.t==='via'?'Viagem: ':x.t==='tar'?'Tarefa: ':'Hoje: ')+x.ti));
const nv=S.alerts.filter(a=>!a.seen).length;if(R.al&&S.role==='ele'&&nv){const a0=S.alerts.filter(a=>!a.seen).sort((a,b)=>b.lvl-a.lvl)[0];go('al'+k+nv,(a0.lvl===3?'🚨 Alerta forte: ':'Alerta: ')+a0.sint.join(', ')+(nv>1?' (+'+(nv-1)+')':'')+'. '+(sugAl(a0).items[0]||'').replace(/^\S+\s/,''))}
if(R.al&&(S.role==='ela'||S.role==='ele')){const o=S.role==='ela'?'ele':'ela',r0=S.rec.filter(x=>x.from===o&&!x.seen).slice(-1)[0];if(r0)go('rc'+r0.id+k,'💌 '+nmR(o)+': '+r0.txt)}
const nd=S.me.filter(e=>!e.seen).length;if(R.al&&S.role==='ela'&&nd){const e0=S.me.find(e=>!e.seen);go('me'+k+nd,'Ele registrou como está'+(e0.sint.length?': '+e0.sint.join(', '):'')+'. '+(sugMe(e0)[0]||'').replace(/^\S+\s/,''))}}
function vCic(){const st=stats(),h=S.hist.slice().sort().reverse();
const summary=st.n?'<div class="box k"><div class="kv"><span>'+(st.n===1?'Último intervalo válido':'Média dos últimos intervalos válidos')+'</span><b>'+st.avg+' dias</b></div>'+(st.n>=2?'<div class="kv"><span>Mais curto / mais longo</span><b>'+st.min+' / '+st.max+' dias</b></div>':'')+'<div class="kv"><span>Intervalos válidos usados</span><b>'+st.n+'</b></div>'+(st.n===2?'<p class="mini">Estimativa inicial baseada em apenas dois intervalos. Ainda não há dados suficientes para avaliar a variação.</p>':'')+'</div>':'<div class="empty">Ainda sem intervalos completos válidos. Cada novo início de menstruação registrado ajuda a formar o histórico.</div>';
return `<h2 style="margin-top:26px">Histórico dos ciclos</h2>`+summary+`<label style="display:flex;gap:10px;align-items:center"><input type="checkbox" id="au" style="width:auto" ${S.auto?'checked':''} ${st.n<2?'disabled':''}>Usar a média dos ciclos na previsão</label><p class="mini">${st.n<2?'A média automática ficará disponível após 2 intervalos válidos (3 inícios registrados). Até lá, a duração atualmente definida continua sendo usada.':'A média automática usa os últimos 6 intervalos válidos. A variação e a faixa de previsão só são avaliadas após 3 intervalos válidos.'} A faixa de 15 a 60 dias é um limite técnico do cálculo, não uma definição de ciclo normal; intervalos longos dentro dessa faixa podem influenciar a média. São estimativas, não garantias.</p>`+(st.out?`<p class="mini">${st.out} intervalo(s) abaixo de 15 ou acima de 60 dias ficam fora da média por limite técnico do aplicativo. Os registros continuam no histórico; essa faixa não é uma classificação médica de normalidade.</p>`:'')+(st.L.length?`<div class="box" style="margin-top:12px">${st.L.slice(-8).reverse().map(x=>{const excluded=x.d<15||x.d>60;return `<div class="kv"><span>${fd(x.a)} → ${fd(x.b)}${excluded?' · fora do cálculo':''}</span><b>${x.d} dias</b></div>`}).join('')}</div>`:'')+`<label for="ha">Adicionar início de um ciclo passado</label><div class="row" style="flex-wrap:nowrap"><input type="date" id="ha" max="${iso(today())}" style="flex:1"><button class="ghost" id="hb">Adicionar</button></div>`+(h.length?`<p class="sub" style="margin:14px 0 6px">Toque para remover:</p><div class="chips">${h.map(d=>`<button class="chip" data-hd="${d}">${fd(d)} ✕</button>`).join('')}</div>`:'')}
function vPers(){const R=S.rem,pm='Notification'in window?Notification.permission:'denied',ck=(i,v,t)=>`<label style="display:flex;gap:10px;align-items:center;margin-top:14px"><input type="checkbox" id="${i}" style="width:auto" ${v?'checked':''}>${t}</label>`;
return `<h2 style="margin-top:26px">Nomes e tema</h2><label for="nh">Nome dela</label><input id="nh" maxlength="20" value="${esc(S.her||'')}" placeholder="Ex.: Ana"><label for="nm">Nome dele</label><input id="nm" maxlength="20" value="${esc(S.him||'')}" placeholder="Ex.: João"><label>Tema</label><div class="seg">${[['auto','Automático'],['light','Claro'],['dark','Escuro']].map(x=>`<button aria-pressed="${S.theme===x[0]}" data-th="${x[0]}">${x[1]}</button>`).join('')}</div><h2 style="margin-top:22px">Lembretes</h2><p class="sub" style="margin-top:0">Os lembretes aparecem enquanto o app estiver aberto. Se o celular não permitir notificação, o aviso aparece aqui dentro.</p>${ck('rpm',R.pm,'Avisar antes da menstruação')}<label for="rd">Quantos dias antes</label><input type="number" id="rd" min="1" max="7" value="${R.days}" style="width:100px">${ck('rpl',R.pl,'Lembrar da pílula (quem registra)')}<label for="rt">Horário da pílula</label><input type="time" id="rt" value="${R.pt}" style="width:140px">${ck('rck',R.ck,'Lembrar do check-in de humor (quem registra)')}<label for="rct">Horário do check-in</label><input type="time" id="rct" value="${R.ct||'21:00'}" style="width:140px">${ck('ral',R.al,'Avisar quando chegar alerta, registro ou recado do outro')}<button class="ghost" id="rbt" style="margin-top:14px;width:100%;padding:12px">${pm==='granted'?'🔔 Notificações ativadas · testar':'🔔 Ativar notificações do celular'}</button>`+vSince()+vDis()+vReconf()+vVer()}
function vCfg(){return `<div class="hd"><div><h1>Opções</h1><p class="sub">Nomes, tema e conexão.</p></div><button class="ghost" id="sw">Trocar</button></div>`+vPers()+ccCloudPanel()}
function lateDays(){const t=today(),l=parse(S.last);if(t<l)return 0;const h=shiftOf(l);return Math.round((t-addD(l,S.cycle+h.pre+h.post))/DAY)}
const kindRaw=(n,pre=0)=>{const ov=S.cycle-14+pre;if(n<=S.period)return'p';if(n===ov)return'o';if(n>=ov-5&&n<=ov+1)return'f';return''};
const kind=(n,pre=0)=>{const k=kindRaw(n,pre);return S.pill&&(k==='o'||k==='f')?'':k};
const fase=(n,pre=0)=>{const ov=S.cycle-14+pre;if(n<=S.period)return'Menstruação';if(!S.pill&&n===ov)return'Ovulação estimada';if(!S.pill&&n>=ov-5&&n<=ov+1)return'Janela fértil estimada';return n<ov?'Fase folicular':'Fase lútea (TPM)'};
function band(){const ls=stats().L.map(x=>x.d).filter(d=>d>=15&&d<=60).slice(-6);if(ls.length<3)return{n:ls.length,w:0,irr:false};const mn=Math.min(...ls),mx=Math.max(...ls),sp=mx-mn;return{n:ls.length,mn,mx,irr:sp>=4,w:Math.min(7,Math.max(1,Math.round(sp/2)))}}
function wSet(){const b=band(),r=new Set();if(b.w){const c=nextPeriod();for(let i=-b.w;i<0;i++)r.add(iso(addD(c,i)))}return r}
function vPrev(np,falta){
const b=band(),st=stats(),sh=d=>String(d.getDate()).padStart(2,'0')+'/'+String(d.getMonth()+1).padStart(2,'0');
if(!b.w){
let base='';
if(st.n===0)base='Ainda não há intervalos válidos no histórico. A data é uma estimativa inicial baseada na duração atualmente definida de '+S.cycle+' dias.';
else if(st.n===1)base='Há apenas um intervalo válido registrado. A data continua sendo uma estimativa inicial baseada na duração atualmente definida de '+S.cycle+' dias.';
else if(S.auto)base='Estimativa inicial baseada na média de 2 intervalos válidos ('+st.avg+' dias). Ainda não há dados suficientes para avaliar a variação.';
else base='Estimativa inicial baseada na duração atualmente definida de '+S.cycle+' dias. A média dos 2 intervalos registrados é '+st.avg+' dias, mas o cálculo automático está desativado.';
return '<div class="kv"><span>Previsão</span><b>Estimativa inicial</b></div><div class="kv"><span>Data estimada</span><b>'+fmt(np)+'</b></div><div class="kv"><span>Faltam (pela estimativa)</span><b>'+falta+' '+(falta===1?'dia':'dias')+'</b></div><p class="mini" style="margin:6px 0 0">'+base+'</p><div class="kv"><span>Regularidade</span><b>Dados insuficientes · registre mais ciclos</b></div>'+(!S.pill?'<p class="mini" style="margin:6px 0 0">Ovulação e janela fértil são estimativas e podem variar. Não use o calendário para evitar gravidez.</p>':'');
}
const lo=addD(np,-b.w),hi=addD(np,b.w),fl=Math.max(0,falta-b.w),fh=falta+b.w;
const basis=S.auto?'Estimativa baseada na média dos últimos intervalos válidos.':'Estimativa com duração atualmente definida de '+S.cycle+' dias; a faixa considera a variação dos intervalos registrados.';
return '<div class="kv"><span>Previsão</span><b>'+basis+'</b></div><div class="kv"><span>Data estimada</span><b>'+(b.irr?'entre '+sh(lo)+' e '+sh(hi):fmt(np)+' (±'+b.w+(b.w>1?' dias':' dia')+')')+'</b></div><div class="kv"><span>Faltam</span><b>'+(b.irr?fl+' a '+fh+' dias':falta+(falta===1?' dia':' dias'))+'</b></div><div class="kv"><span>Regularidade</span><b>'+(b.irr?'Variação maior · ciclos de '+b.mn+' a '+b.mx+' dias':'Variação observada pequena · ciclos de '+b.mn+' a '+b.mx+' dias')+'</b></div>'+(!S.pill?'<p class="mini" style="margin:6px 0 0">Ovulação e janela fértil são estimativas e podem variar. Não use o calendário para evitar gravidez.</p>':'');
}
function cycleEstimateBasis(){const st=stats();if(st.n<2)return 'Estimativa inicial com duração atualmente definida de '+S.cycle+' dias; histórico insuficiente.';if(S.auto)return 'Estimativa pela média dos últimos intervalos válidos ('+S.cycle+' dias).';return 'Estimativa com duração atualmente definida de '+S.cycle+' dias; cálculo automático desativado.'}
function nextPeriod(){const l=parse(S.last),h=shiftOf(l);return addD(l,S.cycle+h.pre+h.post)}
const col=k=>k==='p'?'var(--per)':k==='o'?'var(--ovu)':k==='f'?'var(--fer)':'var(--ln)';
function ring(n,I){const L=I.L,R=112,c=150,pts=[];for(let i=1;i<=L;i++){const a=(i-1)/L*2*Math.PI-Math.PI/2,x=c+R*Math.cos(a),y=c+R*Math.sin(a);pts.push(`<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${i===n?11:7}" fill="${col(kind(i,I.pre))}" ${i===n?'stroke="var(--pl)" stroke-width="3"':''}/>`)}
return `<svg class="ring" viewBox="0 0 300 300" role="img" aria-label="Hoje é o dia ${n} do ciclo de ${I.L} dias">${pts.join('')}<text x="150" y="140" text-anchor="middle" font-family="Fraunces,serif" font-size="58" font-weight="700" fill="var(--pl)">${n}</text><text x="150" y="170" text-anchor="middle" font-size="15" fill="var(--mut)">dia do ciclo</text></svg>`}
function vHoje(){const t=today(),I=info(t),n=I.n,np=nextPeriod(),falta=Math.round((np-t)/DAY),atr=lateDays(),nv=S.alerts.filter(a=>!a.seen).length;
return `<div class="hd"><div><h1>${esc(dName())}</h1><p class="sub">${fmt(t)} (${S.role==='ele'?'acompanhando':'registrando'})</p>${vDias()}</div><button class="ghost" id="sw">Trocar</button></div>${ring(n,I)}<div class="leg" style="justify-content:center;margin:-4px 0 12px"><span><i style="background:var(--per)"></i>Menstruação</span><span><i style="background:var(--fer)"></i>Janela fértil estimada</span><span><i style="background:var(--ovu)"></i>Ovulação estimada</span></div><div class="ph"><b data-k="${kind(n,I.pre)}">${atr>=1&&atr<=14?'Menstruação atrasada':fase(n,I.pre)}</b></div>
<div class="box k">${vPrev(np,falta)}${(st=>st.n?`<div class="kv"><span>Média real</span><b>${st.avg} dias (${st.n} ${st.n===1?'ciclo':'ciclos'})</b></div>`:'')(stats())}${S.role==='ela'&&I.sh?`<div class="kv"><span>Ajuste pelos seus registros</span><b>+${I.sh} ${I.sh===1?'dia':'dias'} (pode variar)</b></div>`:''}${S.role==='ele'?`<div class="kv"><span>Alertas não vistos</span><b>${nv}</b></div>`:''}</div>${S.role==='ela'?`<button class="cta" id="ini" style="margin:0 0 12px">🩸 Minha menstruação começou</button>`:''}${S.role==='ela'&&S.pill?`<button class="ghost" id="pilq" style="width:100%;margin:0 0 12px;padding:12px">💊 Tomei a pílula hoje</button>`:''}
${vRec()}${vCk()}${vLib()}${vSugHoje()}${proxDt()}${proxAg()}${avisos()}<div class="box"><h2>O que isso significa</h2><p style="margin:0">${n>I.L-14&&n<=I.L?'Os dias antes da menstruação podem trazer TPM: mais cansaço, irritação e vontade de comer doce. Um pouco mais de carinho ajuda.':n<=S.period?'Dias de cólica e cansaço são comuns. Pergunte como ela está e ofereça ajuda.':'Fase em que a energia costuma estar mais alta.'}</p></div>`}
function vCal(){const y=calM.getFullYear(),m=calM.getMonth(),first=new Date(y,m,1).getDay(),dias=new Date(y,m+1,0).getDate(),t=iso(today());
const ad=new Set(S.alerts.map(a=>a.date)),ed=new Set(S.role==='ela'?S.ev.filter(e=>!(S.pin&&e.lnk)).map(e=>e.date):[]),np=iso(nextPeriod()),wset=wSet();let h='';['D','S','T','Q','Q','S','S'].forEach(x=>h+=`<b>${x}</b>`);for(let i=0;i<first;i++)h+='<span></span>';
for(let d=1;d<=dias;d++){const dt=new Date(y,m,d),I=info(dt),k=kind(I.n,I.pre),s=iso(dt);h+=`<div data-day="${s}" class="${k} ${s===t?'t':''} ${s===selD?'sd':''} ${wset.has(s)?'w':''} ${ad.has(s)?'a':''} ${ed.has(s)?'e':''}">${d}${agMk(s)}</div>`}
return `<h1>Calendário</h1><p class="sub">${cycleEstimateBasis()}</p><div class="mh"><button id="pv" aria-label="Mês anterior">‹</button><h2 style="margin:0">${MESES[m]} ${y}</h2><button id="nx" aria-label="Próximo mês">›</button></div><div class="cal">${h}</div>
<div class="leg"><span><i style="background:var(--rose)"></i>Menstruação</span><span><i style="background:color-mix(in srgb,var(--sage) 45%,var(--bg))"></i>Janela fértil estimada</span><span><i style="background:var(--sage)"></i>Ovulação estimada</span><span><i style="background:repeating-linear-gradient(135deg,rgba(217,58,75,.5) 0 3px,transparent 3px 6px);border:1px solid var(--ln)"></i>Início possível</span><span><i style="background:var(--lil)"></i>Teve alerta</span>${S.role==='ela'?'<span><i style="background:var(--ink)"></i>Registro seu</span>':''}<span><i style="background:var(--pl)"></i>Agenda</span><span><i style="background:#d6479a"></i>Data especial</span></div>`+vAg()+vDt()}
function vSint(){return `<h1>Como estou hoje</h1><p class="sub">Toque no que você está sentindo e avise quem cuida de você.</p>
<div class="chips" id="chips">${SINT.map(s=>`<button class="chip" aria-pressed="${sel.includes(s[1])}" data-s="${s[1]}">${s[0]} ${s[1]}</button>`).join('')}</div>
<label>Intensidade</label><div class="seg" id="seg">${['Leve','Média','Forte'].map((x,i)=>`<button aria-pressed="${lvl===i+1}" data-l="${i+1}">${x}</button>`).join('')}</div>
<label for="nt">Quer dizer mais alguma coisa?</label><textarea id="nt" rows="3" placeholder="Ex.: preciso de um abraço"></textarea>
<button class="cta" id="send">Avisar meu amor 💌</button>`}
function vAl(){const l=S.alerts;return `<h1>${S.her?'Alertas de '+esc(S.her):'Alertas dela'}</h1><p class="sub">${S.her?'Avisos enviados por '+esc(S.her)+'.':'Avisos enviados pela sua namorada.'}</p>`+(l.length?l.map((a,i)=>`<div class="al ${a.seen?'':'new'}"><b>${a.sint.map(esc).join(', ')}</b> · ${['','leve','média','forte'][a.lvl]}<br><small>${esc(a.date.split('-').reverse().join('/'))} às ${esc(a.time)}</small>${a.note?`<p style="margin:6px 0 0">“${esc(a.note)}”</p>`:''}${(g=>`<div class="tip${g.urg?' urg':''}">${g.urg?'<b>🚨 Alerta forte: priorize ela hoje.</b><br>':''}${g.items.map(esc).join('<br>')}</div>`)(sugAl(a))}${a.seen?'':`<p style="margin:10px 0 0"><button class="ghost" data-seen="${i}">Marcar como visto</button> <button class="ghost" data-go="ide">💡 Ideias do casal</button></p>`}</div>`).join(''):`<div class="empty">Nenhum alerta ainda. Quando ela avisar que não está bem, aparece aqui.</div>`)}
function vAj(){return `<h1>Ajustes</h1><p class="sub">Ajuste conforme o ciclo real dela.</p><label for="l1">Primeiro dia da última menstruação</label><input type="date" id="l1" value="${S.last}"><label for="l2">Duração do ciclo (dias)</label><input type="number" id="l2" min="21" max="40" value="${S.cycle}"><label for="l3">Dias de menstruação</label><input type="number" id="l3" min="2" max="9" value="${S.period}"><label style="display:flex;gap:10px;align-items:center;margin-top:14px"><input type="checkbox" id="l4" style="width:auto" ${S.pill?'checked':''}>Uso pílula anticoncepcional todo dia</label>
<button class="cta" id="sv">Salvar ajustes</button><p class="sub" style="margin-top:18px">As previsões são estimativas e não substituem acompanhamento médico.</p>`+vCic()}
function vInicio(){return `<div style="padding-top:8vh"><h1 style="font-size:34px">${esc(dName())}</h1><p class="sub">Escolha como você quer usar o app.</p><button class="role" data-r="ele"><span>👀</span><b>Acompanhar</b><small>Veja em que fase ela está, o calendário e os alertas de sintomas.</small></button><button class="role" data-r="ela"><span>🌸</span><b>Registrar</b><small>Registre o ciclo e avise quando estiver com dor de cabeça, estresse ou outro sintoma.</small></button><button class="role" data-r="eu"><span>💙</span><b>Meu bem-estar</b><small>Registre suas dores e seu estresse, os motivos e o que você quer dela.</small></button></div>`}
function avisos(){const t=today(),L=[],atr=lateDays();
if(atr>=1)L.push('Pela estimativa atual do calendário, a menstruação está '+atr+(atr===1?' dia':' dias')+' além da data prevista. Isso não confirma gravidez nem indica, por si só, a causa do atraso. '+(S.role==='ela'?'Se ela já começou, toque em “Minha menstruação começou”.':'O início do novo ciclo ainda não foi registrado.'));
if(S.role==='ela'){const dd=e=>Math.round((t-parse(e.date))/DAY),rc=(e,n)=>dd(e)>=0&&dd(e)<=n;const I=info(t);if(I.sh)L.push('Previsão ajustada em +'+I.sh+(I.sh===1?' dia':' dias')+' por: '+I.why.map(k=>(EV.find(x=>x[0]===k)||['','',k])[2].toLowerCase()).join(', ')+'. É uma estimativa: quando a menstruação vier, toque em “Minha menstruação começou”.');
if(!S.pill&&S.ev.some(e=>e.type==='sex'&&e.sub==='Sem proteção'&&rc(e,21)&&['f','o'].includes((I=>kindRaw(I.n,I.pre))(info(parse(e.date))))))L.push('Você registrou relação sem proteção em um dia que coincide com a janela fértil estimada pelo calendário. Isso não confirma que houve ovulação nem determina o risco de gravidez. Se a menstruação atrasar, faça um teste de gravidez.');
if(S.ev.some(e=>e.type==='dia'&&rc(e,21)))L.push('A contracepção de emergência pode alterar a data da próxima menstruação. Se houve relação sem proteção, faça um teste de gravidez 21 dias após essa relação, mesmo que tenha ocorrido sangramento.');
if(S.ev.some(e=>['doe','rem','est','via','son','esq'].includes(e.type)&&rc(e,30)))L.push('Estresse, doença, remédio novo, viagem, sono ruim ou pílula esquecida recentes podem adiantar ou atrasar a menstruação alguns dias.');
if(S.ev.some(e=>e.type==='tes'&&e.sub==='Positivo'&&rc(e,30)))L.push('Você registrou um teste positivo. Resultados positivos costumam ser confiáveis; procure um serviço de saúde para orientação e acompanhamento.');
if(S.ev.some(e=>e.type==='tes'&&e.sub==='Negativo'&&rc(e,30)))L.push('Você registrou um teste negativo. Se ele foi feito cedo demais, pode não descartar gravidez. Se a menstruação não vier, repita em alguns dias; após um segundo resultado negativo e atraso persistente, procure um serviço de saúde.')
if(S.pill)L.push('Com a pílula, a ovulação costuma ser bloqueada, por isso o período fértil não aparece.')}
return L.length?`<div class="box"><h2>Atenção</h2>${L.map(x=>`<p style="margin:0 0 8px">${x}</p>`).join('')}</div>`:''}
function vReg(){const ed=evD||iso(today()),lst=[...S.ev].filter(e=>!(S.pin&&e.lnk)).sort((a,b)=>b.date.localeCompare(a.date)||b.id-a.id).slice(0,30).map(e=>{const x=EV.find(y=>y[0]===e.type)||['','','Registro'];return `<div class="al"><b>${x[1]} ${x[2]}</b>${e.sub?' ('+esc(e.sub)+')':''}<br><small>${e.date.split('-').reverse().join('/')}</small>${e.note?`<p style="margin:6px 0 0">“${esc(e.note)}”</p>`:''}<p style="margin:8px 0 0"><button class="ghost" data-edel="${e.id}">Excluir</button></p></div>`}).join('');
return `<div class="hd"><div><h1>Meus registros</h1><p class="sub">Só você vê estes registros. Estresse, doença, remédio novo, viagem, sono ruim, pílula esquecida e pílula do dia seguinte ajustam a previsão do ciclo.</p></div><button class="ghost" id="sw">Trocar</button></div><label for="ed">Dia</label><input type="date" id="ed" value="${ed}" max="${iso(today())}"><label>O que aconteceu?</label><div class="chips">${EV.map(x=>`<button class="chip" aria-pressed="${evT===x[0]}" data-et="${x[0]}">${x[1]} ${x[2]}</button>`).join('')}</div>${SUBS[evT]?`<label>Detalhe</label><div class="seg wrap">${SUBS[evT].map(s=>`<button aria-pressed="${evS===s}" data-es="${esc(s)}">${esc(s)}</button>`).join('')}</div>`:''}<label for="en">Observação</label><textarea id="en" rows="2" placeholder="Opcional">${esc(evN)}</textarea><button class="cta" id="esave">Salvar registro</button><h2 style="margin-top:22px">Registros recentes</h2>${lst||'<div class="empty">Nenhum registro ainda.</div>'}`}
function vMeu(){const chips=(arr,a,on)=>arr.map(s=>{const n=Array.isArray(s)?s[1]:s,e=Array.isArray(s)?s[0]+' ':'';return `<button class="chip" aria-pressed="${on.includes(n)}" ${a}="${esc(n)}">${e}${esc(n)}</button>`}).join('');
return `<div class="hd"><div><h1>Meu bem-estar</h1><p class="sub">Registre como você está e o que precisa dela.</p></div><button class="ghost" id="sw">Trocar</button></div><label>O que você está sentindo?</label><div class="chips">${chips(SB,'data-bs',bs)}</div><label>Intensidade</label><div class="seg">${['Leve','Média','Forte'].map((x,i)=>`<button aria-pressed="${bl===i+1}" data-bl="${i+1}">${x}</button>`).join('')}</div><label>Motivos</label><div class="chips">${chips(MOT,'data-bm',bm)}</div><label>O que você quer dela?</label><div class="chips">${chips(NEC,'data-bn',bn)}</div><label for="bt">Quer dizer mais alguma coisa?</label><textarea id="bt" rows="3" placeholder="Ex.: dia pesado, queria te ver"></textarea><button class="cta" id="bsend">Salvar e avisar ela 💙</button>`}
const meCard=(e,i,her)=>{const d=e.date.split('-').reverse().join('/'),tips=e.need.map(n=>(NEC.find(x=>x[1]===n)||[])[2]).filter(Boolean).slice(0,2);return `<div class="al ${her&&!e.seen?'new':''}"><b>${e.sint.length?e.sint.map(esc).join(', '):'Sem sintomas'}</b>${e.sint.length?' ('+['','leve','média','forte'][e.lvl]+')':''}<br><small>${d} às ${esc(e.time)}</small>${e.mot.length?`<p style="margin:6px 0 0">Motivos: ${e.mot.map(esc).join(', ')}</p>`:''}${e.need.length?`<p style="margin:6px 0 0">${her?'Ele quer':'Você quer'}: ${e.need.map(esc).join(', ')}</p>`:''}${e.note?`<p style="margin:6px 0 0">“${esc(e.note)}”</p>`:''}${her?`<div class="tip${e.lvl===3&&e.sint.length?' urg':''}">${(g=>g.length?g.map(esc).join('<br>'):'💡 Pergunte como ele está.')(sugMe(e))}</div>`:''}${her&&!e.seen?`<p style="margin:10px 0 0"><button class="ghost" data-ms="${i}">Marcar como visto</button> <button class="ghost" data-go="ide">💡 Ideias do casal</button></p>`:''}</div>`};
const maisVezes=k=>{const c={};S.me.forEach(e=>e[k].forEach(x=>c[x]=(c[x]||0)+1));return Object.entries(c).sort((a,b)=>b[1]-a[1]).slice(0,3).map(x=>esc(x[0])+' ('+x[1]+')').join(', ')||'-'};
function vHist(){const l=S.me;return `<div class="hd"><div><h1>Histórico</h1><p class="sub">Seus registros e o que mais se repete.</p></div><button class="ghost" id="sw">Trocar</button></div>`+(l.length?`<div class="box k"><div class="kv"><span>Mais sentido</span><b>${maisVezes('sint')}</b></div><div class="kv"><span>Principais motivos</span><b>${maisVezes('mot')}</b></div><div class="kv"><span>O que mais pede</span><b>${maisVezes('need')}</b></div></div>`+l.map((e,i)=>meCard(e,i,false)).join(''):`<div class="empty">Nenhum registro ainda. Use a tela Como estou para começar.</div>`)}
function vDele(){const l=S.me;return `<div class="hd"><div><h1>${S.him?'Como '+esc(S.him)+' está':'Como ele está'}</h1><p class="sub">O que ele registrou sobre dores, estresse e o que quer de você.</p></div><button class="ghost" id="sw">Trocar</button></div>`+(l.length?l.map((e,i)=>meCard(e,i,true)).join(''):`<div class="empty">Nenhum registro dele ainda. Quando ele registrar, aparece aqui.</div>`)}

function render(){applyAppTheme(S.theme);document.body.classList.toggle('m',S.role==='ele'||S.role==='eu');document.body.classList.toggle('locked',!!(S.setup&&S.role));document.getElementById('app').classList.toggle('refresh-enabled',!!(S.setup&&S.role));document.querySelector('nav').style.display=(S.setup&&S.role)?'':'none';document.querySelector('nav').classList.toggle('six',(rtOf()||[]).length>5);if(!S.setup||!S.role){menuOpen=false;iniOpen=false;['mnu','dlg'].forEach(i=>{const e=document.getElementById(i);if(e)e.innerHTML=''});document.getElementById('nav').innerHTML='';document.getElementById('app').innerHTML=vOnb();bind();return}if(!rtOf().includes(tab))tab=rtOf()[0];if(tab!=='int')intOk=false;const nv=S.alerts.filter(a=>!a.seen).length,nd=S.me.filter(e=>!e.seen).length;
const T=[['hoje','🌸','Hoje'],['cal','📅','Calendário'],['sint','💬','Como estou'],['al','🔔','Alertas'],['dele','💙','Dele'],['meu','📝','Como estou'],['hist','📈','Histórico'],['reg','📓','Registros'],['gra','📊','Padrões'],['ide','💡','Ideias'],['int','💞','Intimidade'],['aj','🌸','Ciclo'],['cfg','⚙️','Opções']].filter(x=>rtOf().includes(x[0]));
const bd=x=>x[0]==='al'?nv:x[0]==='dele'?nd:0,dot=n=>n?`<i class="dot">${n}</i>`:'',pri=T.slice(0,3),rest=T.slice(3),btn=x=>`<button data-t="${x[0]}" ${tab===x[0]?'aria-current="true"':''}><i>${x[1]}</i>${x[2]}${dot(bd(x))}</button>`;
document.getElementById('nav').innerHTML=pri.map(btn).join('')+`<button id="mn" aria-expanded="${menuOpen}" aria-haspopup="dialog" ${rest.some(x=>x[0]===tab)||menuOpen?'aria-current="true"':''}><i>☰</i>Menu${dot(rest.reduce((a,x)=>a+bd(x),0))}</button>`;
document.getElementById('mnu').innerHTML=menuOpen?`<div class="ov" id="ov"></div><div class="sheet" role="dialog" aria-label="Menu"><div class="grip"></div><div class="mg">${T.map(x=>`<button class="mi" data-t="${x[0]}" ${tab===x[0]?'aria-current="true"':''}><i>${x[1]}</i>${x[2]}${dot(bd(x))}</button>`).join('')}</div>${S.setup?'':'<button class="ghost" id="sw2" style="width:100%;padding:12px">🔄 Trocar de modo</button>'}</div>`:'';
let hh=({hoje:vHoje,cal:vCal,sint:vSint,al:vAl,aj:vAj,meu:vMeu,hist:vHist,dele:vDele,reg:vReg,cfg:vCfg,int:vIntG,ide:vIde,gra:vGra})[tab]();if(S.setup)hh=hh.replace(/<button class="ghost" id="sw">Trocar<\/button>/g,'');document.getElementById('app').innerHTML=(S.setup&&S.role?'<button class="refresh-control" id="refresh-view" type="button" aria-label="Atualizar esta área" title="Atualizar esta área">↻</button>':'')+hh;bind()}
function bind(){document.querySelectorAll('[data-r]').forEach(b=>b.onclick=()=>{if(S.setup)return;S.role=b.dataset.r;tab=S.role==='eu'?'meu':'hoje';try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}save();render()});const sw=document.getElementById('sw');if(sw)sw.onclick=()=>{if(S.setup)return;S.role=null;save();render()};const ini=document.getElementById('ini');if(ini)ini.onclick=()=>{iniOpen=true;iniD=iso(today());render()};document.querySelectorAll('[data-t]').forEach(b=>b.onclick=()=>{tab=b.dataset.t;try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}menuOpen=false;render();scrollTo(0,0)});const refreshView=document.getElementById('refresh-view');if(refreshView)refreshView.onclick=()=>{try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}location.reload()};
const q=s=>document.querySelector(s);
const ccJoinPreview=q('#cc-invite-preview');
if(ccJoinPreview)ccJoinPreview.oninput=e=>{CC_CLOUD_STATE={...CC_CLOUD_STATE,joinInput:e.target.value};};
const ccQr=q('#cc-invite-qr');
if(ccQr){
  const fallback=q('#cc-qr-fallback');
  const link=CC_CLOUD_STATE.invite
    ?location.origin+location.pathname+'?convite='+encodeURIComponent(CC_CLOUD_STATE.invite.token)
    :'';
  if(window.QRCode&&typeof window.QRCode.toCanvas==='function'){
    window.QRCode.toCanvas(ccQr,link,{width:220,margin:2,errorCorrectionLevel:'M'},error=>{
      if(fallback)fallback.textContent=error?'QR Code indisponível. Use o código ou link abaixo.':'A outra pessoa pode escanear este QR Code.';
    });
  }else if(fallback){
    fallback.textContent='QR Code indisponível no momento. Use o código ou link abaixo.';
  }
}
if(q('#cc-connect'))q('#cc-connect').onclick=async()=>{
  const task=ccConnectIdentity();
  render();
  try{
    await task;
    render();
    toast(CC_CLOUD_STATE.coupleId?'Identidade conectada ao espaço existente.':'Identidade criada. Agora crie o espaço do casal.');
  }catch(error){
    render();
    toast('Falha na conexão. Confira a mensagem exibida.');
  }
};
if(q('#cc-create'))q('#cc-create').onclick=async()=>{
  const task=ccCreateCouple();
  render();
  try{
    await task;
    render();
    toast('Espaço do casal criado com segurança.');
  }catch(error){
    render();
    toast('Não foi possível criar o espaço. Confira a mensagem exibida.');
  }
};
const ccRun=async(task,message)=>{
  render();
  try{await task;render();toast(message)}
  catch(error){CC_CLOUD_STATE={...CC_CLOUD_STATE,error:error&&error.message?error.message:'Falha na operação.'};render();toast(CC_CLOUD_STATE.error)}
};
if(q('#cc-create-invite'))q('#cc-create-invite').onclick=()=>ccRun(ccGenerateInvite(),'Convite criado. Compartilhe o código ou link.');
if(q('#cc-request-join'))q('#cc-request-join').onclick=()=>{
  const value=q('#cc-invite-input')?.value||'';
  return ccRun(ccRequestJoin(value),'Pedido enviado. Aguarde a aprovação.');
};
if(q('#cc-check-request'))q('#cc-check-request').onclick=()=>ccRun(ccCheckInviteRequest(),'Status do pedido atualizado.');
if(q('#cc-refresh-requests'))q('#cc-refresh-requests').onclick=()=>ccRun(ccRefreshInviteRequests(),'Pedidos atualizados.');
if(q('#cc-cancel-invite'))q('#cc-cancel-invite').onclick=()=>{
  if(!confirm('Cancelar este convite? Ele não poderá mais ser utilizado.'))return;
  return ccRun(ccCancelInvite(CC_CLOUD_STATE.invite?.invite_id),'Convite cancelado.');
};
if(q('#cc-save-device-name'))q('#cc-save-device-name').onclick=()=>ccRun(ccSaveDeviceName(q('#cc-device-name')?.value||''),'Nome do aparelho salvo e compartilhado.');
if(q('#cc-refresh-device-names'))q('#cc-refresh-device-names').onclick=()=>ccRun(ccLoadDeviceNames(),'Nomes dos aparelhos atualizados.');
if(q('#cc-leave-couple'))q('#cc-leave-couple').onclick=()=>{
  const owner=CC_CLOUD_STATE.slot===1;
  const message=owner
    ?'Desvincular este aparelho? A outra pessoa assumirá a sala como responsável. Os dados e registros serão mantidos.'
    :'Desvincular este aparelho? O responsável continuará com a sala. Os dados e registros serão mantidos.';
  if(!confirm(message))return;
  return ccRun(ccLeaveCouple(),'Aparelho desvinculado. Você já pode entrar em outra sala ou criar um novo espaço.');
};
if(q('#cc-copy-code'))q('#cc-copy-code').onclick=async()=>{
  try{await navigator.clipboard.writeText(CC_CLOUD_STATE.invite.code);toast('Código copiado.')}
  catch(error){toast('Não foi possível copiar automaticamente. Selecione e copie o código.')}
};
if(q('#cc-copy-link'))q('#cc-copy-link').onclick=async()=>{
  const link=location.origin+location.pathname+'?convite='+encodeURIComponent(CC_CLOUD_STATE.invite?.token||'');
  try{await navigator.clipboard.writeText(link);toast('Link copiado.')}
  catch(error){toast('Não foi possível copiar automaticamente. Selecione e copie o link.')}
};
document.querySelectorAll('[data-cc-approve]').forEach(b=>b.onclick=()=>ccRun(ccReviewInviteRequest(b.dataset.ccApprove,true),'Entrada aprovada. O segundo aparelho já pode se vincular.'));
document.querySelectorAll('[data-cc-reject]').forEach(b=>b.onclick=()=>ccRun(ccReviewInviteRequest(b.dataset.ccReject,false),'Pedido recusado.'));

const tg=(a,get,set)=>document.querySelectorAll('['+a+']').forEach(b=>b.onclick=()=>{const v=b.getAttribute(a),c=get();set(c.includes(v)?c.filter(x=>x!==v):[...c,v]);b.setAttribute('aria-pressed',get().includes(v))});
tg('data-bs',()=>bs,v=>bs=v);tg('data-bm',()=>bm,v=>bm=v);tg('data-bn',()=>bn,v=>bn=v);
document.querySelectorAll('[data-bl]').forEach(b=>b.onclick=()=>{bl=+b.dataset.bl;document.querySelectorAll('[data-bl]').forEach(x=>x.setAttribute('aria-pressed',+x.dataset.bl===bl))});
if(q('#bsend'))q('#bsend').onclick=()=>{if(!bs.length&&!bn.length){toast('Escolha um sintoma ou o que você quer dela');return}const n=new Date();S.me.unshift({sint:bs,lvl:bs.length?bl:0,mot:bm,need:bn,note:q('#bt').value.trim(),date:iso(n),time:pad(n.getHours())+':'+pad(n.getMinutes()),seen:false});save();bs=[];bm=[];bn=[];bl=1;tab='hist';render();toast('Registro salvo 💙')};
document.querySelectorAll('[data-ms]').forEach(b=>b.onclick=()=>{S.me[+b.dataset.ms].seen=true;save();render()});
document.querySelectorAll('[data-et]').forEach(b=>b.onclick=()=>{evT=evT===b.dataset.et?'':b.dataset.et;evS='';render()});
document.querySelectorAll('[data-es]').forEach(b=>b.onclick=()=>{evS=b.dataset.es;render()});
if(q('#ed'))q('#ed').onchange=e=>{evD=e.target.value};
if(q('#en'))q('#en').oninput=e=>{evN=e.target.value};
if(q('#esave'))q('#esave').onclick=()=>{if(!evT){toast('Escolha o que aconteceu');return}S.ev.push({id:Date.now(),type:evT,sub:evS,date:evD||iso(today()),note:evN.trim()});save();evT='';evS='';evD='';evN='';render();toast('Registro salvo. Próxima menstruação: '+fmt(nextPeriod()))};
document.querySelectorAll('[data-edel]').forEach(b=>b.onclick=()=>{S.ev=S.ev.filter(x=>String(x.id)!==b.dataset.edel);save();render()});
if(q('#pilq'))q('#pilq').onclick=()=>{const h=iso(today());if(S.ev.some(e=>e.type==='pil'&&e.date===h)){toast('Já registrado hoje');return}S.ev.push({id:Date.now(),type:'pil',sub:'',date:h,note:''});save();toast('Pílula registrada')};
if(q('#pv')){q('#pv').onclick=()=>{calM=new Date(calM.getFullYear(),calM.getMonth()-1,1);render()};q('#nx').onclick=()=>{calM=new Date(calM.getFullYear(),calM.getMonth()+1,1);render()}}
document.querySelectorAll('[data-s]').forEach(b=>b.onclick=()=>{const s=b.dataset.s;sel=sel.includes(s)?sel.filter(x=>x!==s):[...sel,s];b.setAttribute('aria-pressed',sel.includes(s))});
document.querySelectorAll('[data-l]').forEach(b=>b.onclick=()=>{lvl=+b.dataset.l;document.querySelectorAll('[data-l]').forEach(x=>x.setAttribute('aria-pressed',+x.dataset.l===lvl))});
if(q('#send'))q('#send').onclick=()=>{if(!sel.length){toast('Escolha pelo menos um sintoma');return}const n=new Date();S.alerts.unshift({sint:sel,lvl,note:q('#nt').value.trim(),date:iso(n),time:pad(n.getHours())+':'+pad(n.getMinutes()),seen:false});save();sel=[];lvl=1;tab='hoje';render();toast('Aviso enviado 💌')};
document.querySelectorAll('[data-seen]').forEach(b=>b.onclick=()=>{S.alerts[+b.dataset.seen].seen=true;save();render()});
if(q('#sv'))q('#sv').onclick=()=>{const l=q('#l1').value,c=+q('#l2').value,p=+q('#l3').value;if(!l||c<21||c>40||p<2||p>9||p>=c-14){toast('Confira os valores');return}if(l>iso(today())){toast('A data não pode ser no futuro');return}if(S.hist.some(d=>d>l)){toast('A data escolhida é anterior a um ciclo já registrado. Corrija o histórico primeiro.');return}const previous=S.last;if(previous!==l)S.hist=[...new Set([...S.hist,previous].filter(d=>d!==l))].sort();S.last=l;S.cycle=c;S.period=p;S.pill=q('#l4').checked;S.auto=false;save();tab='hoje';render();toast(previous!==l?'Data e ajustes salvos. Histórico preservado; cálculo automático desativado.':'Ajustes salvos. Cálculo automático desativado.')}
document.querySelectorAll('[data-th]').forEach(b=>b.onclick=()=>{S.theme=b.dataset.th;save();render()});
if(q('#nh'))q('#nh').oninput=e=>{S.her=e.target.value.trim().slice(0,20);save()};
if(q('#nm'))q('#nm').oninput=e=>{S.him=e.target.value.trim().slice(0,20);save()};
[['rpm','pm'],['rpl','pl'],['ral','al'],['rck','ck']].forEach(([i,k])=>{if(q('#'+i))q('#'+i).onchange=e=>{S.rem[k]=e.target.checked;save();checkRem()}});
if(q('#rd'))q('#rd').onchange=e=>{S.rem.days=Math.min(7,Math.max(1,+e.target.value||2));save()};
if(q('#rt'))q('#rt').onchange=e=>{S.rem.pt=e.target.value||'20:00';save()};
if(q('#rbt'))q('#rbt').onclick=async()=>{if(!('Notification'in window)){toast('Este navegador não permite notificações');return}try{await Notification.requestPermission()}catch(e){}notify('Nosso Ciclo','Pronto! Os lembretes vão aparecer assim.');render()};
if(q('#au'))q('#au').onchange=e=>{if(e.target.checked&&stats().n<2){e.target.checked=false;toast('Registre pelo menos 2 intervalos válidos para ativar a média automática');return}S.auto=e.target.checked;syncAutoCycle();save();render()};
if(q('#hb'))q('#hb').onclick=()=>{const v=q('#ha').value;if(!v||v>iso(today())){toast('Escolha uma data até hoje');return}if(S.hist.includes(v)||v===S.last){toast('Esse início já está registrado');return}S.hist.push(v);syncAutoCycle();save();render();toast('Ciclo adicionado')};
document.querySelectorAll('[data-hd]').forEach(b=>b.onclick=()=>{const d=b.dataset.hd;if(!S.hist.includes(d))return;if(!confirm('Remover o início de '+fd(d)+' do histórico? Isso recalculará a média e poderá alterar as previsões.'))return;S.hist=S.hist.filter(x=>x!==d);syncAutoCycle();save();render();toast('Registro removido; média e previsões atualizadas.')});
document.querySelectorAll('[data-day]').forEach(b=>b.onclick=()=>{selD=b.dataset.day;agE='';render();const h=document.getElementById('agp');if(h)h.scrollIntoView({behavior:'smooth',block:'nearest'})});
document.querySelectorAll('[data-agt]').forEach(b=>b.onclick=()=>{agT=b.dataset.agt;render()});
if(q('#agti'))q('#agti').oninput=e=>{agTi=e.target.value};
if(q('#agte'))q('#agte').onchange=e=>{agE=e.target.value};
if(q('#agth'))q('#agth').onchange=e=>{agH=e.target.value};
if(q('#agsave'))q('#agsave').onclick=()=>{const ti=agTi.trim();if(!ti){toast('Escreva o que é');return}const e=agT==='via'&&agE&&agE>=selD?agE:'';S.ag.push({id:Date.now(),t:agT,ti,date:selD,end:e,h:agT==='via'?'':agH,done:false});save();agTi='';agE='';agH='';render();toast('Adicionado ao calendário')};
document.querySelectorAll('[data-agd]').forEach(b=>b.onclick=()=>{const x=S.ag.find(y=>String(y.id)===b.dataset.agd);if(x){x.done=!x.done;save();render()}});
document.querySelectorAll('[data-agx]').forEach(b=>b.onclick=()=>{S.ag=S.ag.filter(y=>String(y.id)!==b.dataset.agx);save();render()});
if(q('#mn'))q('#mn').onclick=()=>{menuOpen=!menuOpen;render()};
if(q('#ov'))q('#ov').onclick=()=>{menuOpen=false;render()};
if(q('#sw2'))q('#sw2').onclick=()=>{if(S.setup)return;S.role=null;menuOpen=false;save();render()};
document.querySelectorAll('[data-xt]').forEach(b=>b.onclick=()=>{iT=iT===b.dataset.xt?'':b.dataset.xt;iS='';render()});
document.querySelectorAll('[data-xs]').forEach(b=>b.onclick=()=>{iS=b.dataset.xs;render()});
document.querySelectorAll('[data-xr]').forEach(b=>b.onclick=()=>{iR=iR===+b.dataset.xr?0:+b.dataset.xr;render()});
document.querySelectorAll('[data-xw]').forEach(b=>b.onclick=()=>{iW=iW===b.dataset.xw?'':b.dataset.xw;render()});
tg('data-xg',()=>iTg,v=>iTg=v);
if(q('#xd'))q('#xd').onchange=e=>{iD=e.target.value};
if(q('#xn'))q('#xn').oninput=e=>{iN=e.target.value};
if(q('#xi'))q('#xi').oninput=e=>{iI=e.target.value};
if(q('#xsave'))q('#xsave').onclick=()=>{if(!iT){toast('Escolha o tipo do momento');return}if(iT==='rel'&&!iS){toast('Escolha a proteção');return}const d=iD||iso(today()),id=Date.now();S.int.push({id,date:d,t:iT,sub:iS,r:iR,tags:iTg,who:iW,note:iN.trim(),idea:iI.trim()});if(iT==='rel')S.ev.push({id:id+1,type:'sex',sub:iS,date:d,note:'',lnk:id});save();iT='';iS='';iR=0;iTg=[];iW='';iN='';iI='';iD='';render();toast('Momento salvo 💞')};
document.querySelectorAll('[data-xx]').forEach(b=>b.onclick=()=>{const id=+b.dataset.xx;S.int=S.int.filter(x=>x.id!==id);S.ev=S.ev.filter(x=>x.lnk!==id);save();render()});
if(q('#lkgo'))q('#lkgo').onclick=()=>{const now=Date.now();if(now<lkT){toast('Aguarde '+Math.ceil((lkT-now)/1000)+'s para tentar de novo');return}const v=q('#lk').value;if(S.pin&&hp(v,S.pin.s)===S.pin.h){intOk=true;lkN=0;render()}else{lkN++;if(lkN>=5){lkN=0;lkT=now+30000;toast('Muitas tentativas. Aguarde 30s')}else toast('PIN incorreto');q('#lk').value=''}};
if(q('#lk'))q('#lk').onkeydown=e=>{if(e.key==='Enter')q('#lkgo').click()};
if(q('#lkfg'))q('#lkfg').onclick=()=>{if(!confirm('Apagar TODOS os momentos da aba Intimidade (e os registros de relação ligados a eles) e remover o PIN? Isso não pode ser desfeito.'))return;const ids=S.int.map(x=>x.id);S.ev=S.ev.filter(x=>!ids.includes(x.lnk));S.int=[];S.pin=null;intOk=false;save();render();toast('Aba reiniciada')};
if(q('#pset'))q('#pset').onclick=()=>{const v=q('#pn').value;if(!/^\d{4,6}$/.test(v)){toast('Use de 4 a 6 números');return}const sl=Math.random().toString(36).slice(2,8);S.pin={s:sl,h:hp(v,sl)};intOk=true;save();render();toast('PIN salvo 🔒')};
if(q('#prem'))q('#prem').onclick=()=>{S.pin=null;save();render();toast('PIN removido')};
if(q('#plock'))q('#plock').onclick=()=>{intOk=false;render()};
document.querySelectorAll('[data-dtt]').forEach(b=>b.onclick=()=>{dTp=b.dataset.dtt;render()});
if(q('#dtn'))q('#dtn').oninput=e=>{dTn=e.target.value};
if(q('#dtd'))q('#dtd').onchange=e=>{dD=e.target.value};
if(q('#dtr'))q('#dtr').onchange=e=>{dR=e.target.checked};
if(q('#dtsave'))q('#dtsave').onclick=()=>{const ti=dTn.trim();if((dTp==='niv'||dTp==='out')&&!ti){toast('Escreva o nome');return}if(!dD){toast('Escolha a data');return}S.dt.push({id:Date.now(),t:dTp,ti,date:dD,rep:dTp==='out'?dR:true});save();dTn='';dD='';render();toast('Data salva 🎉')};
document.querySelectorAll('[data-dtx]').forEach(b=>b.onclick=()=>{S.dt=S.dt.filter(x=>String(x.id)!==b.dataset.dtx);save();render()});
document.querySelectorAll('[data-idc]').forEach(b=>b.onclick=()=>{ideC=b.dataset.idc;render()});
document.querySelectorAll('[data-idf]').forEach(b=>b.onclick=()=>{ideF=b.dataset.idf;render()});
document.querySelectorAll('[data-idw]').forEach(b=>b.onclick=()=>{ideW=ideW===b.dataset.idw?'':b.dataset.idw;render()});
if(q('#iti'))q('#iti').oninput=e=>{ideT=e.target.value};
if(q('#ino'))q('#ino').oninput=e=>{ideN=e.target.value};
if(q('#isave'))q('#isave').onclick=()=>{const ti=ideT.trim();if(!ti){toast('Escreva a ideia');return}S.ideas.push({id:Date.now(),c:ideC,ti,note:ideN.trim(),who:ideW,done:false});save();ideT='';ideN='';ideW='';render();toast('Ideia salva 💡')};
document.querySelectorAll('[data-idd]').forEach(b=>b.onclick=()=>{const x=S.ideas.find(y=>String(y.id)===b.dataset.idd);if(x){x.done=!x.done;save();render()}});
document.querySelectorAll('[data-idx]').forEach(b=>b.onclick=()=>{S.ideas=S.ideas.filter(y=>String(y.id)!==b.dataset.idx);save();render()});
document.querySelectorAll('[data-ida]').forEach(b=>b.onclick=()=>{const x=S.ideas.find(y=>String(y.id)===b.dataset.ida);if(!x)return;agT='ati';agTi=x.ti;agE='';agH='';selD=iso(today());tab='cal';render();scrollTo(0,0);toast('Escolha o dia no calendário e toque em Adicionar',5000)});
document.querySelectorAll('[data-go]').forEach(b=>b.onclick=()=>{tab=b.dataset.go;render();scrollTo(0,0)});
document.querySelectorAll('[data-gf]').forEach(b=>b.onclick=()=>{graF=b.dataset.gf;render()});
if(q('#rct'))q('#rct').onchange=e=>{S.rem.ct=e.target.value||'21:00';save()};
document.querySelectorAll('[data-ck]').forEach(b=>b.onclick=()=>{const k=iso(today()),v=+b.dataset.ck;if(S.ck[k]===v)delete S.ck[k];else S.ck[k]=v;save();render();if(S.ck[k])toast('Humor registrado '+MOOD[v-1][0])});
drawDsc();drawDlg();
if(q('#fab'))q('#fab').onclick=()=>{hidden=true;askPin=false;render()};
if(q('#dnow'))q('#dnow').onclick=()=>{hidden=true;askPin=false;render()};
if(q('#dscT'))q('#dscT').onclick=()=>{const n=Date.now();hdTaps=n-hdT<700?hdTaps+1:1;hdT=n;if(hdTaps>=3){hdTaps=0;if(S.pin){askPin=true;render();const i=q('#dpin');if(i)i.focus()}else{hidden=false;render()}}};
if(q('#dpin'))q('#dpin').onkeydown=e=>{if(e.key!=='Enter')return;const now=Date.now(),v=e.target.value;if(now<lkT){e.target.value='';return}if(S.pin&&hp(v,S.pin.s)===S.pin.h){hidden=false;askPin=false;lkN=0;render()}else{lkN++;if(lkN>=5){lkN=0;lkT=now+30000}e.target.value=''}};
if(q('#dnm'))q('#dnm').oninput=e=>{S.dis.name=e.target.value.trim().slice(0,20);save();document.title=dName()};
[['dfab','fab'],['dauto','auto'],['dnt','nt']].forEach(([i,k])=>{if(q('#'+i))q('#'+i).onchange=e=>{S.dis[k]=e.target.checked;save();if(k==='fab')render()}});
if(q('#dsn'))q('#dsn').onchange=e=>{const v=e.target.value;if(v&&v<=iso(today())){S.since=v;save();render();toast('Contagem ajustada')}};
document.querySelectorAll('[data-lb]').forEach(b=>b.onclick=()=>{const k=iso(today()),v=+b.dataset.lb,L=S.lib[k]||(S.lib[k]={});if(L[S.role]===v)delete L[S.role];else L[S.role]=v;if(!Object.keys(L).length)delete S.lib[k];save();render()});
if(q('#lsh'))q('#lsh').onchange=e=>{S.libSh[S.role]=e.target.checked;save();render()};
document.querySelectorAll('[data-dq]').forEach(b=>b.onclick=()=>{iniD=iso(addD(today(),-(+b.dataset.dq)));render()});
if(q('#dsd'))q('#dsd').onchange=e=>{iniD=e.target.value;render()};
if(q('#dov'))q('#dov').onclick=()=>{iniOpen=false;render()};
if(q('#dcan'))q('#dcan').onclick=()=>{iniOpen=false;render()};
if(q('#dok'))q('#dok').onclick=()=>{const d=iniD||iso(today()),r=setStart(d);if(r==='inv'){toast('Escolha uma data até hoje');return}if(r==='dup'){toast('Esse início já está registrado');return}iniOpen=false;render();toast('Início registrado: '+fd(d)+(d===iso(today())?' (hoje)':''))};
document.querySelectorAll('[data-ob]').forEach(b=>b.onclick=()=>{if(S.setup||!ob)return;obSync();ob.role=b.dataset.ob;ob.err='';render()});
document.querySelectorAll('[data-ob-mode]').forEach(b=>b.onclick=()=>{if(!ob)return;obSync();ob.connectionMode=b.dataset.obMode;ob.err='';render()});
if(q('#obb'))q('#obb').onclick=()=>{if(!ob)return;obSync();ob.step=Math.max(0,ob.step-1);ob.err='';render();scrollTo(0,0)};
if(q('#obnx'))q('#obnx').onclick=()=>{if(!ob)return;obSync();const e=obCheck(ob.step);if(e){ob.err=e;render();return}if(ob.step>=OBN){obFinish();return}ob.step++;ob.err='';render();scrollTo(0,0)};
if(!S.setup)document.querySelectorAll('#app input').forEach(i=>i.onkeydown=e=>{if(e.key==='Enter'&&i.type!=='checkbox'){e.preventDefault();const n=q('#obnx');if(n)n.click()}});
if(q('#rcfg'))q('#rcfg').onclick=()=>{const now=Date.now();if(S.pin){if(now<lkT){toast('Aguarde alguns segundos para tentar de novo');return}const v=(q('#rcp')||{}).value||'';if(hp(v,S.pin.s)!==S.pin.h){lkN++;if(lkN>=5){lkN=0;lkT=now+30000}toast('PIN incorreto');return}lkN=0}if(!confirm('Refazer a configuração inicial? Seus registros serão mantidos.'))return;S.setup=false;ob=null;menuOpen=false;iniOpen=false;save();render();scrollTo(0,0)};
const sendRec=t=>{t=(t||'').trim();if(!t)return;const n=new Date();S.rec.push({id:Date.now(),from:S.role,txt:t,date:iso(today()),time:pad(n.getHours())+':'+pad(n.getMinutes()),seen:false});S.rec=S.rec.slice(-50);save();render();toast('Recado enviado 💌')};
document.querySelectorAll('[data-rs]').forEach(b=>b.onclick=()=>sendRec(RECP[S.role][+b.dataset.rs]));
if(q('#rsend'))q('#rsend').onclick=()=>sendRec(q('#rcin').value);
if(q('#rcin'))q('#rcin').onkeydown=e=>{if(e.key==='Enter')q('#rsend').click()};
document.querySelectorAll('[data-rv]').forEach(b=>b.onclick=()=>{const x=S.rec.find(y=>String(y.id)===b.dataset.rv);if(x){x.seen=true;save();render()}});
document.querySelectorAll('[data-ru]').forEach(b=>b.onclick=()=>{S.rec=S.rec.filter(y=>String(y.id)!==b.dataset.ru);save();render()});
}
['mnu','dsc','dlg'].forEach(ensureDomContainer);registerDiagnosticListeners(showErr);hidden=!!(S.dis.auto&&S.role&&S.setup);render();ccRestoreIdentity().then(()=>render()).catch(()=>render());setTimeout(checkRem,300);setInterval(checkRem,60000);bindAppLifecycle(()=>{if(document.hidden&&S.dis.auto&&S.role&&!hidden){hidden=true;askPin=false;render()}if(document.hidden&&intOk){intOk=false;render()}},()=>{if(menuOpen){menuOpen=false;render()}});;;
