let CC_SECURE_PERSIST_QUEUE=Promise.resolve();
let CC_SECURE_PERSIST_ERROR='';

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
if(!window.CCSecureStorage||!window.CCSecureStorage.isUnlocked()){
CC_SECURE_PERSIST_ERROR='O cofre está bloqueado. A alteração não foi gravada.';
return false;
}
let snapshot;
try{snapshot=JSON.parse(JSON.stringify(state))}
catch(error){CC_SECURE_PERSIST_ERROR='Não foi possível preparar os dados para gravação criptografada.';return false}
CC_SECURE_PERSIST_QUEUE=CC_SECURE_PERSIST_QUEUE.then(()=>window.CCSecureStorage.put('ciclo-v1',snapshot)).then(()=>{
CC_SECURE_PERSIST_ERROR='';
window.__CC_BOOT_STATE=snapshot;
}).catch(error=>{
CC_SECURE_PERSIST_ERROR='Falha ao salvar dados criptografados: '+(error&&error.message?error.message:'erro desconhecido');
try{window.dispatchEvent(new CustomEvent('cc-secure-storage-error',{detail:{message:CC_SECURE_PERSIST_ERROR}}))}catch(ignore){}
});
return true;
}
try{
if(typeof ccSyncPrepareState==='function')ccSyncPrepareState(state);
localStorage.setItem('ciclo-v1',JSON.stringify(state));
if(typeof ccSyncQueueState==='function')ccSyncQueueState(state);
return true;
}catch(e){try{persistError('Falha ao preparar a sincronização local: '+(e&&e.message?e.message:'erro desconhecido'))}catch(ignore){}return false}
}

function flushSecurePersistence(){
return CC_SECURE_PERSIST_QUEUE.then(()=>{
if(CC_SECURE_PERSIST_ERROR)throw new Error(CC_SECURE_PERSIST_ERROR);
return true;
});
}
function getSecurePersistenceError(){return CC_SECURE_PERSIST_ERROR}
function persistError(message){try{localStorage.setItem('ciclo-err',message)}catch(e){}}
function readPersistedError(){try{return localStorage.getItem('ciclo-err')||''}catch(e){return ''}}
