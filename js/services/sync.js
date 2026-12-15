/*
 * Sincronização local-first: allowlist, chaves estáveis e outbox persistente.
 * Este módulo ainda não faz chamadas de rede; a fila só será consumida
 * pelo sincronizador remoto após a implementação de concorrência/revisões.
 */
const CC_SYNC_KEYS_STORAGE='cc-sync-keys-v1';
const CC_SYNC_OUTBOX_STORAGE='cc-sync-outbox-v1';
const CC_SYNC_SNAPSHOT_STORAGE='cc-sync-snapshot-v1';
const CC_SYNC_RECORD_TYPES=Object.freeze({
  alerts:'alert',me:'wellbeing',rec:'note',ideas:'idea',ck:'mood',hist:'cycle_history',lib:'libido'
});

function ccSyncReadJson(key,fallback){
  try{const raw=localStorage.getItem(key);if(!raw)return fallback;const value=JSON.parse(raw);return value&&typeof value==='object'&&!Array.isArray(value)?value:fallback}
  catch(error){return fallback}
}
function ccSyncWriteJson(key,value){
  try{localStorage.setItem(key,JSON.stringify(value));return true}catch(error){return false}
}
function ccSyncUuid(){
  if(window.crypto&&typeof window.crypto.randomUUID==='function')return window.crypto.randomUUID();
  if(window.crypto&&typeof window.crypto.getRandomValues==='function'){
    const bytes=new Uint8Array(16);window.crypto.getRandomValues(bytes);
    bytes[6]=(bytes[6]&15)|64;bytes[8]=(bytes[8]&63)|128;
    const hex=Array.from(bytes,value=>value.toString(16).padStart(2,'0')).join('');
    return hex.slice(0,8)+'-'+hex.slice(8,12)+'-'+hex.slice(12,16)+'-'+hex.slice(16,20)+'-'+hex.slice(20);
  }
  throw new Error('Este aparelho não oferece geração segura de identificadores.');
}
function ccSyncPrepareState(state){
  if(!state||typeof state!=='object')return;
  ['alerts','me','rec','ideas'].forEach(name=>{
    if(!Array.isArray(state[name]))return;
    state[name].forEach(item=>{
      if(item&&typeof item==='object'&&!Array.isArray(item)&&!item._ccSyncId)item._ccSyncId=ccSyncUuid();
    });
  });
}
function ccSyncStableKey(scope,legacyId,keys){
  const source=String(legacyId===undefined||legacyId===null?'':legacyId);
  if(!source)throw new Error('Registro sem identificador estável; sincronização bloqueada para evitar duplicidade.');
  const mapKey=scope+':'+source;
  if(!keys[mapKey])keys[mapKey]=ccSyncUuid();
  return keys[mapKey];
}
function ccSyncDate(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
  const [y,m,d]=value.split('-').map(Number),date=new Date(y,m-1,d);
  return date.getFullYear()===y&&date.getMonth()===m-1&&date.getDate()===d;
}
function ccSyncText(value,max=500){return typeof value==='string'?value.slice(0,max):''}
function ccSyncRecord(type,key,data){
  if(!key||!data||typeof data!=='object'||Array.isArray(data))return null;
  return {record_type:type,record_key:key,data};
}
function ccSyncBuildRecords(state){
  if(!state||typeof state!=='object')return [];
  ccSyncPrepareState(state);
  const keys=ccSyncReadJson(CC_SYNC_KEYS_STORAGE,{});
  const records=[];
  const addList=(stateKey,type,fields)=>{
    const list=Array.isArray(state[stateKey])?state[stateKey]:[];
    list.forEach(item=>{
      if(!item||typeof item!=='object'||Array.isArray(item))return;
      const legacyId=item._ccSyncId||item.id;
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
  (Array.isArray(state.hist)?state.hist:[]).forEach(date=>{
    if(ccSyncDate(date))records.push(ccSyncRecord('cycle_history',ccSyncStableKey('hist',date,keys),{date}));
  });
  const role=state.role,sharing=state.libSh&&typeof state.libSh==='object'?state.libSh:{};
  const libido=state.lib&&typeof state.lib==='object'?state.lib:{};
  if((role==='ela'||role==='ele')&&sharing[role]===true){
    Object.entries(libido).forEach(([date,values])=>{
      if(!ccSyncDate(date)||!values||typeof values!=='object'||Array.isArray(values))return;
      const value=values[role];
      if(!Number.isInteger(Number(value))||Number(value)<1||Number(value)>5)return;
      records.push(ccSyncRecord('libido',ccSyncStableKey('lib:'+role,date,keys),{date,role,value:Number(value)}));
    });
  }
  if(!ccSyncWriteJson(CC_SYNC_KEYS_STORAGE,keys))throw new Error('Não foi possível salvar as chaves locais de sincronização.');
  return records;
}
function ccSyncRecordId(record){return record.record_type+':'+record.record_key}
function ccSyncQueueState(state){
  const records=ccSyncBuildRecords(state),snapshot=ccSyncReadJson(CC_SYNC_SNAPSHOT_STORAGE,{}),outbox=ccSyncReadJson(CC_SYNC_OUTBOX_STORAGE,{});
  const current={};
  records.forEach(record=>{
    const id=ccSyncRecordId(record),serialized=JSON.stringify(record);
    current[id]=serialized;
    if(snapshot[id]!==serialized)outbox[id]={record_type:record.record_type,record_key:record.record_key,data:record.data,deleted:false,queued_at:Date.now()};
  });
  Object.keys(snapshot).forEach(id=>{
    if(current[id]!==undefined)return;
    const old=outbox[id];
    const split=id.indexOf(':');
    if(split<1)return;
    outbox[id]={record_type:id.slice(0,split),record_key:id.slice(split+1),data:null,deleted:true,queued_at:Date.now()};
  });
  if(!ccSyncWriteJson(CC_SYNC_OUTBOX_STORAGE,outbox))throw new Error('Não foi possível gravar a fila local de sincronização.');
  if(!ccSyncWriteJson(CC_SYNC_SNAPSHOT_STORAGE,current))throw new Error('Não foi possível atualizar o estado local da fila de sincronização.');
  return Object.keys(outbox).length;
}
function ccSyncQueueStatus(){
  const outbox=ccSyncReadJson(CC_SYNC_OUTBOX_STORAGE,{});
  return {pending:Object.keys(outbox).length,networkEnabled:false};
}
