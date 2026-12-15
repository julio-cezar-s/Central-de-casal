function loadState(){try{return JSON.parse(localStorage.getItem('ciclo-v1'))}catch(e){return null}}
function persistState(state){try{localStorage.setItem('ciclo-v1',JSON.stringify(state))}catch(e){}}
function persistError(message){try{localStorage.setItem('ciclo-err',message)}catch(e){}}
function readPersistedError(){try{return localStorage.getItem('ciclo-err')||''}catch(e){return ''}}
