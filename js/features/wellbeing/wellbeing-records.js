let bs=[],bm=[],bn=[],bl=1,sel=[],lvl=1;

function bindWellbeingRecords(){
  const q=s=>document.querySelector(s);
  const toggleGroup=(attribute,get,set)=>document.querySelectorAll('['+attribute+']').forEach(button=>button.onclick=()=>{
    const value=button.getAttribute(attribute),current=get();
    set(current.includes(value)?current.filter(item=>item!==value):[...current,value]);
    button.setAttribute('aria-pressed',get().includes(value));
  });
  toggleGroup('data-bs',()=>bs,value=>bs=value);
  toggleGroup('data-bm',()=>bm,value=>bm=value);
  toggleGroup('data-bn',()=>bn,value=>bn=value);
  document.querySelectorAll('[data-bl]').forEach(button=>button.onclick=()=>{
    bl=+button.dataset.bl;
    document.querySelectorAll('[data-bl]').forEach(item=>item.setAttribute('aria-pressed',+item.dataset.bl===bl));
  });
  if(q('#bsend'))q('#bsend').onclick=()=>{
    if(!bs.length&&!bn.length){toast('Escolha um sintoma ou o que você quer dela');return}
    const now=new Date();
    S.me.unshift({sint:bs,lvl:bs.length?bl:0,mot:bm,need:bn,note:q('#bt').value.trim(),date:iso(now),time:pad(now.getHours())+':'+pad(now.getMinutes()),seen:false});
    save();bs=[];bm=[];bn=[];bl=1;tab='hist';render();toast('Registro salvo 💙');
  };
  document.querySelectorAll('[data-ms]').forEach(button=>button.onclick=()=>{S.me[+button.dataset.ms].seen=true;save();render()});
  document.querySelectorAll('[data-s]').forEach(button=>{
    button.onclick=()=>{
      const symptom=button.dataset.s;sel=sel.includes(symptom)?sel.filter(item=>item!==symptom):[...sel,symptom];
      button.setAttribute('aria-pressed',sel.includes(symptom));
    };
  });
  document.querySelectorAll('[data-l]').forEach(button=>button.onclick=()=>{
    lvl=+button.dataset.l;
    document.querySelectorAll('[data-l]').forEach(item=>item.setAttribute('aria-pressed',+item.dataset.l===lvl));
  });
  if(q('#send'))q('#send').onclick=()=>{
    if(!sel.length){toast('Escolha pelo menos um sintoma');return}
    const now=new Date();
    S.alerts.unshift({sint:sel,lvl,note:q('#nt').value.trim(),date:iso(now),time:pad(now.getHours())+':'+pad(now.getMinutes()),seen:false});
    save();sel=[];lvl=1;tab='hoje';render();toast('Aviso enviado 💌');
  };
  document.querySelectorAll('[data-alert-open]').forEach(button=>button.onclick=()=>{alOpen=+button.dataset.alertOpen;render();scrollTo(0,0)});
  document.querySelectorAll('[data-seen]').forEach(button=>button.onclick=()=>{S.alerts[+button.dataset.seen].seen=true;save();render()});
  if(q('#al-back'))q('#al-back').onclick=()=>{alOpen=null;render();scrollTo(0,0)};
}
