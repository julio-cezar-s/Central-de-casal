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
}
