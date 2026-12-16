function loadState(){
if(window.CC_SECURE_MODE===true){
const state=window.__CC_BOOT_STATE;
return state&&typeof state==='object'&&!Array.isArray(state)?state:null;
}
let raw;
try{raw=localStorage.getItem('ciclo-v1')}catch(e){return null}
if(raw===null)return null;
try{
const state=JSON.parse(raw);
if(state&&typeof state==='object'&&!Array.isArray(state))return state;
}catch(e){}
try{if(localStorage.getItem('ciclo-v1-backup')===null)localStorage.setItem('ciclo-v1-backup',raw)}catch(e){}
return null;
}
function persistState(state){
if(window.CC_SECURE_MODE===true){
window.__CC_BOOT_STATE=state;
window.CCSecureStorage.put('ciclo-v1',state).catch(e=>{try{persistError('Falha ao salvar dados criptografados: '+(e&&e.message?e.message:'erro desconhecido'))}catch(ignore){}});
return;
}
try{
if(typeof ccSyncPrepareState==='function')ccSyncPrepareState(state);
localStorage.setItem('ciclo-v1',JSON.stringify(state));
if(typeof ccSyncQueueState==='function')ccSyncQueueState(state);
}catch(e){try{persistError('Falha ao preparar a sincronização local: '+(e&&e.message?e.message:'erro desconhecido'))}catch(ignore){}}
}
function persistError(message){try{localStorage.setItem('ciclo-err',message)}catch(e){}}
function readPersistedError(){try{return localStorage.getItem('ciclo-err')||''}catch(e){return ''}}
