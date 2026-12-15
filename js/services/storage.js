function loadState(){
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
function persistState(state){try{localStorage.setItem('ciclo-v1',JSON.stringify(state))}catch(e){}}
function persistError(message){try{localStorage.setItem('ciclo-err',message)}catch(e){}}
function readPersistedError(){try{return localStorage.getItem('ciclo-err')||''}catch(e){return ''}}
