/* Navegação principal, menu e seleção de áreas. Dependências globais: S, tab, menuOpen, graF, save, render. */
function bindNavigation(){
const q=s=>document.querySelector(s);
document.querySelectorAll('[data-r]').forEach(b=>b.onclick=()=>{if(S.setup)return;S.role=b.dataset.r;tab=S.role==='eu'?'meu':'hoje';try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}save();render()});const sw=document.getElementById('sw');if(sw)sw.onclick=()=>{if(S.setup)return;S.role=null;save();render()};
document.querySelectorAll('[data-t]').forEach(b=>b.onclick=()=>{tab=b.dataset.t;fabOpen=false;try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}menuOpen=false;render();scrollTo(0,0)});
const homeFab=q('#home-fab');
if(homeFab)homeFab.onclick=()=>{fabOpen=!fabOpen;render()};
document.querySelectorAll('[data-fab-action]').forEach(button=>button.onclick=()=>{
  const action=button.dataset.fabAction;
  fabOpen=false;
  if(action==='recado'){
    const menu=q('#home-fab-actions'),fab=q('#home-fab'),form=q('#recado-form');
    if(menu)menu.hidden=true;
    if(fab){fab.setAttribute('aria-expanded','false');fab.setAttribute('aria-label','Abrir atalhos');fab.textContent='+'}
    if(form){form.open=true;form.scrollIntoView({behavior:'smooth',block:'center'});setTimeout(()=>q('#rcin')?.focus(),250)}
    return;
  }
  tab=action==='ideia'?'ide':(S.role==='ela'?'sint':'meu');
  try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}
  render();scrollTo(0,0);
});const refreshView=document.getElementById('refresh-view');if(refreshView)refreshView.onclick=()=>{try{sessionStorage.setItem('cc-active-tab',tab)}catch(e){}location.reload()};
if(q('#mn'))q('#mn').onclick=()=>{menuOpen=!menuOpen;render()};
if(q('#ov'))q('#ov').onclick=()=>{menuOpen=false;render()};
if(q('#sw2'))q('#sw2').onclick=()=>{if(S.setup)return;S.role=null;menuOpen=false;save();render()};
document.querySelectorAll('[data-go]').forEach(b=>b.onclick=()=>{tab=b.dataset.go;render();scrollTo(0,0)});
document.querySelectorAll('[data-gf]').forEach(b=>b.onclick=()=>{graF=b.dataset.gf;render()});
}
