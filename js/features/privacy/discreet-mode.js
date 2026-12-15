/* Apresentação do modo discreto e da tela neutra. Estado e eventos permanecem no controlador. */
const vDsc=()=>`<div class="dsc"><h1 id="dscT">${esc(((S.dis&&S.dis.name)||'').trim()||'Notas')}</h1><p>Nenhuma nota.</p>${askPin?'<input type="password" id="dpin" inputmode="numeric" maxlength="6" autocomplete="off" aria-label="PIN" style="margin-top:28px;width:120px;padding:8px;border:1px solid #ccc;border-radius:8px;background:#fff;color:#222;text-align:center;font-size:20px">':''}</div>`;
function drawDsc(){const d=document.getElementById('dsc');if(!d)return;d.innerHTML=hidden?vDsc():(S.role&&S.setup&&S.dis.fab!==false?'<button class="fab" id="fab" aria-label="Esconder agora">🙈</button>':'');['app','nav','mnu'].forEach(i=>{const e=i==='nav'?document.querySelector('nav'):document.getElementById(i);if(e&&e.toggleAttribute)e.toggleAttribute('inert',hidden)});document.title=dName()}
function vDis(){const D=S.dis,c=(i,v,t)=>`<label style="display:flex;gap:10px;align-items:center;margin-top:14px"><input type="checkbox" id="${i}" style="width:auto" ${v?'checked':''}>${t}</label>`;
return `<h2 style="margin-top:26px">🙈 Modo discreto</h2><p class="sub" style="margin-top:0">Esconde o app na hora com uma tela neutra de “notas”. Para voltar, toque 3 vezes no título${S.pin?' e digite o PIN':'. Defina um PIN na aba Intimidade para também pedir senha'}.</p>${c('dfab',D.fab!==false,'Mostrar o botão 🙈 nas telas')}${c('dauto',D.auto,'Esconder ao abrir e ao sair do app')}${c('dnt',D.nt,'Notificações discretas (sem mostrar o conteúdo)')}<label for="dnm">Nome do app (opcional)</label><input id="dnm" maxlength="20" value="${esc(D.name||'')}" placeholder="Ex.: Notas"><p class="mini" style="margin:6px 0 0">Aparece na aba, nos títulos, nas notificações e na tela neutra.</p><button class="ghost" id="dnow" style="margin-top:14px;width:100%;padding:12px">🙈 Esconder agora</button>`}


/* Eventos do modo discreto. Os estados hidden, askPin, hdTaps, hdT, lkN e lkT permanecem no controlador principal porque são compartilhados. */
function bindDiscreetMode(){
const q=s=>document.querySelector(s);
if(q('#fab'))q('#fab').onclick=()=>{hidden=true;askPin=false;render()};
if(q('#dnow'))q('#dnow').onclick=()=>{hidden=true;askPin=false;render()};
if(q('#dscT'))q('#dscT').onclick=()=>{const n=Date.now();hdTaps=n-hdT<700?hdTaps+1:1;hdT=n;if(hdTaps>=3){hdTaps=0;if(S.pin){askPin=true;render();const i=q('#dpin');if(i)i.focus()}else{hidden=false;render()}}};
if(q('#dpin'))q('#dpin').onkeydown=e=>{if(e.key!=='Enter')return;const now=Date.now(),v=e.target.value;if(now<lkT){e.target.value='';return}if(S.pin&&hp(v,S.pin.s)===S.pin.h){hidden=false;askPin=false;lkN=0;render()}else{lkN++;if(lkN>=5){lkN=0;lkT=now+30000}e.target.value=''}};
if(q('#dnm'))q('#dnm').oninput=e=>{S.dis.name=e.target.value.trim().slice(0,20);save();document.title=dName()};
[['dfab','fab'],['dauto','auto'],['dnt','nt']].forEach(([i,k])=>{if(q('#'+i))q('#'+i).onchange=e=>{S.dis[k]=e.target.checked;save();if(k==='fab')render()}});

}
