// Eventos de registro do ciclo e pílula.
// Dependências globais: S, evT, evS, evD, evN, render, toast, save, iso, today, fmt, nextPeriod.
function bindCycleRecords(){
const q=s=>document.querySelector(s);
document.querySelectorAll('[data-et]').forEach(b=>b.onclick=()=>{evT=evT===b.dataset.et?'':b.dataset.et;evS='';render()});
document.querySelectorAll('[data-es]').forEach(b=>b.onclick=()=>{evS=b.dataset.es;render()});
if(q('#ed'))q('#ed').onchange=e=>{evD=e.target.value};
if(q('#en'))q('#en').oninput=e=>{evN=e.target.value};
if(q('#esave'))q('#esave').onclick=()=>{if(!evT){toast('Escolha o que aconteceu');return}S.ev.push({id:Date.now(),type:evT,sub:evS,date:evD||iso(today()),note:evN.trim()});save();evT='';evS='';evD='';evN='';render();toast('Registro salvo. Próxima menstruação: '+fmt(nextPeriod()))};
document.querySelectorAll('[data-edel]').forEach(b=>b.onclick=()=>{S.ev=S.ev.filter(x=>String(x.id)!==b.dataset.edel);save();render()});
if(q('#pilq'))q('#pilq').onclick=()=>{const h=iso(today());if(S.ev.some(e=>e.type==='pil'&&e.date===h)){toast('Já registrado hoje');return}S.ev.push({id:Date.now(),type:'pil',sub:'',date:h,note:''});save();toast('Pílula registrada')};
if(q('#sv'))q('#sv').onclick=()=>{const l=q('#l1').value,c=+q('#l2').value,p=+q('#l3').value;if(!l||c<21||c>40||p<2||p>9||p>=c-14){toast('Confira os valores');return}if(l>iso(today())){toast('A data não pode ser no futuro');return}if(S.hist.some(d=>d>l)){toast('A data escolhida é anterior a um ciclo já registrado. Corrija o histórico primeiro.');return}const previous=S.last;if(previous!==l)S.hist=[...new Set([...S.hist,previous].filter(d=>d!==l))].sort();S.last=l;S.cycle=c;S.period=p;S.pill=q('#l4').checked;S.auto=false;save();tab='hoje';render();toast(previous!==l?'Data e ajustes salvos. Histórico preservado; cálculo automático desativado.':'Ajustes salvos. Cálculo automático desativado.')}







if(q('#au'))q('#au').onchange=e=>{if(e.target.checked&&stats().n<2){e.target.checked=false;toast('Registre pelo menos 2 intervalos válidos para ativar a média automática');return}S.auto=e.target.checked;syncAutoCycle();save();render()};
if(q('#hb'))q('#hb').onclick=()=>{const v=q('#ha').value;if(!v||v>iso(today())){toast('Escolha uma data até hoje');return}if(S.hist.includes(v)||v===S.last){toast('Esse início já está registrado');return}S.hist.push(v);syncAutoCycle();save();render();toast('Ciclo adicionado')};
document.querySelectorAll('[data-hd]').forEach(b=>b.onclick=()=>{const d=b.dataset.hd;if(!S.hist.includes(d))return;if(!confirm('Remover o início de '+fd(d)+' do histórico? Isso recalculará a média e poderá alterar as previsões.'))return;S.hist=S.hist.filter(x=>x!==d);syncAutoCycle();save();render();toast('Registro removido; média e previsões atualizadas.')});

const ini=document.getElementById('ini');if(ini)ini.onclick=()=>{iniOpen=true;iniD=iso(today());render()};
const oldini=document.getElementById('oldini');if(oldini)oldini.onclick=()=>{iniOpen=true;iniD=iso(addD(today(),-1));render()};
document.querySelectorAll('[data-dq]').forEach(b=>b.onclick=()=>{iniD=iso(addD(today(),-(+b.dataset.dq)));render()});
if(q('#dsd'))q('#dsd').onchange=e=>{iniD=e.target.value;render()};
if(q('#dov'))q('#dov').onclick=()=>{iniOpen=false;render()};
if(q('#dcan'))q('#dcan').onclick=()=>{iniOpen=false;render()};
if(q('#dok'))q('#dok').onclick=()=>{const d=iniD||iso(today()),r=setStart(d);if(r==='inv'){toast('Escolha uma data até hoje');return}if(r==='dup'){toast('Esse início já está registrado');return}iniOpen=false;render();toast('Início registrado: '+fd(d)+(d===iso(today())?' (hoje)':''))};

}
