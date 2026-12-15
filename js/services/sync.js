/*
 * Base segura de sincronização.
 * Não envia dados: apenas converte o estado local em registros allowlist
 * e atribui chaves UUID estáveis sem modificar os registros originais.
 */
const CC_SYNC_KEYS_STORAGE='cc-sync-keys-v1';
const CC_SYNC_RECORD_TYPES=Object.freeze({
  alerts:'alert',
  me:'wellbeing',
  rec:'note',
  ideas:'idea',
  ck:'mood',
  hist:'cycle_history',
  lib:'libido'
});

function ccSyncReadKeys(){
  try{
    const raw=localStorage.getItem(CC_SYNC_KEYS_STORAGE);
    const value=raw?JSON.parse(raw):{};
    return value&&typeof value==='object'&&!Array.isArray(value)?value:{};
  }catch(error){return {}}
}

function ccSyncWriteKeys(keys){
  try{localStorage.setItem(CC_SYNC_KEYS_STORAGE,JSON.stringify(keys));return true}
  catch(error){return false}
}

function ccSyncUuid(){
  if(window.crypto&&typeof window.crypto.randomUUID==='function')return window.crypto.randomUUID();
  if(window.crypto&&typeof window.crypto.getRandomValues==='function'){
    const bytes=new Uint8Array(16);
    window.crypto.getRandomValues(bytes);
    bytes[6]=(bytes[6]&15)|64;
    bytes[8]=(bytes[8]&63)|128;
    const hex=Array.from(bytes,value=>value.toString(16).padStart(2,'0')).join('');
    return hex.slice(0,8)+'-'+hex.slice(8,12)+'-'+hex.slice(12,16)+'-'+hex.slice(16,20)+'-'+hex.slice(20);
  }
  throw new Error('Este aparelho não oferece geração segura de identificadores.');
}

function ccSyncStableKey(scope,legacyId,keys){
  const source=String(legacyId===undefined||legacyId===null?'':legacyId);
  if(!source)throw new Error('Registro sem identificador estável; sincronização bloqueada para evitar duplicidade.');
  const mapKey=scope+':'+source;
  if(!keys[mapKey])keys[mapKey]=ccSyncUuid();
  return keys[mapKey];
}

function ccSyncText(value,max=1000){
  return typeof value==='string'?value.slice(0,max):'';
}

function ccSyncDate(value){
  return typeof value==='string'&&/^\\d{4}-\\d{2}-\\d{2}$/.test(value)?value:null;
}

function ccSyncRecord(type,key,data){
  if(!key||!data||typeof data!=='object'||Array.isArray(data))return null;
  return {record_type:type,record_key:key,data};
}

/*
 * Somente os tipos explicitamente listados aqui podem sair do aparelho.
 * Registros pessoais (ev/int), agenda, datas especiais, perfil, PIN,
 * lembretes, tema e configurações do dispositivo são deliberadamente excluídos.
 */
function ccSyncBuildRecords(state){
  if(!state||typeof state!=='object')return [];
  const keys=ccSyncReadKeys();
  const records=[];
  const addList=(stateKey,type,fields)=>{
    const list=Array.isArray(state[stateKey])?state[stateKey]:[];
    list.forEach(item=>{
      if(!item||typeof item!=='object'||Array.isArray(item))return;
      const legacyId=item.id;
      if(legacyId===undefined||legacyId===null||String(legacyId)==='')return;
      const data={};
      fields.forEach(field=>{
        const value=item[field];
        if(typeof value==='string')data[field]=ccSyncText(value,field==='note'||field==='txt'?2000:500);
        else if(typeof value==='boolean'||(typeof value==='number'&&Number.isFinite(value)))data[field]=value;
        else if(Array.isArray(value))data[field]=value.filter(x=>typeof x==='string').slice(0,20).map(x=>ccSyncText(x,80));
      });
      if(data.date!==undefined&&!ccSyncDate(data.date))return;
      const record=ccSyncRecord(type,ccSyncStableKey(stateKey,legacyId,keys),data);
      if(record)records.push(record);
    });
  };
  addList('alerts','alert',['sint','lvl','note','date','time','seen']);
  addList('me','wellbeing',['sint','mot','need','lvl','note','date','time','seen']);
  addList('rec','note',['from','txt','date','time','seen']);
  addList('ideas','idea',['c','ti','note','who','done']);

  const moods=state.ck&&typeof state.ck==='object'&&!Array.isArray(state.ck)?state.ck:{};
  Object.entries(moods).forEach(([date,value])=>{
    if(!ccSyncDate(date)||!Number.isInteger(Number(value))||Number(value)<1||Number(value)>5)return;
    records.push(ccSyncRecord('mood',ccSyncStableKey('ck',date,keys),{date,value:Number(value)}));
  });

  const history=Array.isArray(state.hist)?state.hist:[];
  history.forEach(date=>{
    if(!ccSyncDate(date))return;
    records.push(ccSyncRecord('cycle_history',ccSyncStableKey('hist',date,keys),{date}));
  });

  const role=state.role;
  const sharing=state.libSh&&typeof state.libSh==='object'?state.libSh:{};
  const libido=state.lib&&typeof state.lib==='object'?state.lib:{};
  if((role==='ela'||role==='ele')&&sharing[role]===true){
    Object.entries(libido).forEach(([date,values])=>{
      if(!ccSyncDate(date)||!values||typeof values!=='object'||Array.isArray(values))return;
      const value=values[role];
      if(!Number.isInteger(Number(value))||Number(value)<1||Number(value)>5)return;
      records.push(ccSyncRecord('libido',ccSyncStableKey('lib:'+role,date,keys),{date,role,value:Number(value)}));
    });
  }

  if(!ccSyncWriteKeys(keys))throw new Error('Não foi possível salvar as chaves locais de sincronização. Nenhum registro foi enviado.');
  return records;
}
