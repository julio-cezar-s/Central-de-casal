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
