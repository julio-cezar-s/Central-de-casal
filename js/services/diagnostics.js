function showAppError(message,version,escapeHtml,showToast){
persistError(version+' | '+message);
let panel=document.getElementById('errp');
if(!panel){panel=document.createElement('div');panel.id='errp';document.body.appendChild(panel)}
panel.innerHTML='<div class="errp"><b>⚠️ Erro no app</b> (versão '+version+')<br>'+escapeHtml(message)+'<br><button class="ghost" id="errc" style="margin-top:8px">Copiar</button> <button class="ghost" id="errx" style="margin-top:8px">Fechar</button></div>';
const copy=document.getElementById('errc'),close=document.getElementById('errx');
if(copy)copy.onclick=()=>{try{navigator.clipboard.writeText(version+' | '+message);showToast('Copiado')}catch(_){showToast('Copie o texto manualmente')}};
if(close)close.onclick=()=>{panel.innerHTML=''};
}
function versionInfoMarkup(version,escapeHtml){
const last=readPersistedError();
return '<p class="mini" style="margin-top:22px">Versão '+version+(last?'<br>Último erro: '+escapeHtml(last):'')+'</p>';
}
function registerDiagnosticListeners(showError){
window.addEventListener('error',event=>showError((event.message||'erro desconhecido')+(event.lineno?' (linha '+event.lineno+')':'')));
window.addEventListener('unhandledrejection',event=>showError('Promessa: '+((event.reason&&event.reason.message)||event.reason)));
}
