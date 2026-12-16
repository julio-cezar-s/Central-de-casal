/*
 * Sincronização local-first: allowlist, chaves estáveis e outbox persistente.
 * O envio e recebimento são explícitos; dados fora da allowlist permanecem locais.
 */
const CC_SYNC_KEYS_STORAGE='cc-sync-keys-v1';
const CC_SYNC_OUTBOX_STORAGE='cc-sync-outbox-v1';
const CC_SYNC_SNAPSHOT_STORAGE='cc-sync-snapshot-v1';
const CC_SYNC_RECORD_TYPES=Object.freeze({
  alerts:'alert',me:'wellbeing',rec:'note',ideas:'idea',ck:'mood',hist:'cycle_history',lib:'libido'
});

function ccSyncReadJson(key,fallback){
  let raw;
  try{raw=localStorage.getItem(key)}
  catch(error){throw new Error('Não foi possível ler o armazenamento local de sincronização. Nenhuma pendência foi descartada.')}
  if(raw===null)return fallback;
  let value;
  try{value=JSON.parse(raw)}
  catch(error){throw new Error('Os dados locais de sincronização estão corrompidos ('+key+'). O conteúdo original foi preservado e a sincronização foi interrompida.')}
  if(!value||typeof value!=='object'||Array.isArray(value)){
    throw new Error('O formato dos dados locais de sincronização é inválido ('+key+'). O conteúdo original foi preservado e a sincronização foi interrompida.');
  }
  return value;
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
function ccSyncDateKey(scope,type,date,role,keys){
  const mapKey=scope+':'+(role?role+':':'')+date;
  if(!keys[mapKey])keys[mapKey]='cc1:'+type+':'+(role||'all')+':'+date;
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
  if(window.CC_SECURE_MODE===true)return [];
  if(!state||typeof state!=='object')return [];
  ccSyncPrepareState(state);
  const keys=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),{});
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
    records.push(ccSyncRecord('mood',ccSyncDateKey('ck','mood',date,'',keys),{date,value:Number(value)}));
  });
  (Array.isArray(state.hist)?state.hist:[]).forEach(date=>{
    if(ccSyncDate(date))records.push(ccSyncRecord('cycle_history',ccSyncDateKey('hist','cycle_history',date,'',keys),{date}));
  });
  const cloud=typeof CC_CLOUD_STATE!=='undefined'?CC_CLOUD_STATE:null;
  const role=cloud&&cloud.phase==='linked'&&cloud.personRole===state.role?cloud.personRole:null;
  const sharingEnabled=!!(cloud&&cloud.phase==='linked'&&cloud.personRole===state.role&&cloud.libidoShareEnabled===true);
  const libido=state.lib&&typeof state.lib==='object'?state.lib:{};
  if((role==='ela'||role==='ele')&&sharingEnabled){
    Object.entries(libido).forEach(([date,values])=>{
      if(!ccSyncDate(date)||!values||typeof values!=='object'||Array.isArray(values))return;
      const value=values[role];
      if(!Number.isInteger(Number(value))||Number(value)<1||Number(value)>5)return;
      records.push(ccSyncRecord('libido',ccSyncDateKey('lib', 'libido', date, role, keys),{date,role,value:Number(value)}));
    });
  }
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),keys))throw new Error('Não foi possível salvar as chaves locais de sincronização.');
  return records;
}
function ccSyncRecordId(record){return record.record_type+':'+record.record_key}
function ccSyncQueueState(state){
  if(window.CC_SECURE_MODE===true)return 0;
  const records=ccSyncBuildRecords(state),snapshot=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),{}),outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  const remote=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_REMOTE_STORAGE),{});
  const cloud=typeof CC_CLOUD_STATE!=='undefined'?CC_CLOUD_STATE:null;
  const canShareLibido=!!(cloud&&cloud.phase==='linked'&&['ela','ele'].includes(cloud.personRole)&&cloud.personRole===state.role&&cloud.libidoShareEnabled===true);
  if(canShareLibido){
    Object.keys(outbox).forEach(id=>{
      const pending=outbox[id];
      if(pending&&pending.record_type==='libido'&&(!pending.data||pending.data.role!==cloud.personRole))delete outbox[id];
    });
    Object.keys(snapshot).forEach(id=>{
      if(!id.startsWith('libido:'))return;
      let previous=null;
      try{previous=JSON.parse(snapshot[id])}catch(error){}
      if(!previous||!previous.data||previous.data.role!==cloud.personRole)delete snapshot[id];
    });
  }
  if(!canShareLibido){
    let removedLibidoPending=false;
    Object.keys(outbox).forEach(id=>{if(outbox[id]&&outbox[id].record_type==='libido'){delete outbox[id];removedLibidoPending=true}});
    if(removedLibidoPending&&!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),outbox))throw new Error('O consentimento foi atualizado, mas não foi possível limpar a fila pendente de libido. A fila foi preservada para nova tentativa.');
  }
  if(cloud&&cloud.phase==='linked'&&!ccSyncImportApproved()){
    const baseline={};
    records.forEach(record=>baseline[ccSyncRecordId(record)]=JSON.stringify(record));
    if(!canShareLibido){
      Object.keys(snapshot).forEach(id=>{
        if(!id.startsWith('libido:'))return;
        let previous=null;
        try{previous=JSON.parse(snapshot[id])}catch(error){}
        if(!cloud||!cloud.personRole||!previous||!previous.data||previous.data.role===cloud.personRole)baseline[id]=snapshot[id];
      });
    }
    if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),baseline))throw new Error('Não foi possível preparar a referência local antes da importação.');
    return 0;
  }
  const current={};
  records.forEach(record=>{
    const id=ccSyncRecordId(record),serialized=JSON.stringify(record);
    current[id]=serialized;
    const pending=outbox[id];
    const pendingMatches=!!pending&&!pending.deleted&&JSON.stringify(pending.data||{})===JSON.stringify(record.data||{});
    const missingOnServer=!Object.prototype.hasOwnProperty.call(remote,id);
    // Um snapshot local não prova que o servidor recebeu o registro.
    // Isso também recupera registros que foram marcados como baseline antes
    // da autorização explícita de importação.
    if(snapshot[id]!==serialized||(missingOnServer&&!pendingMatches)){
      if(!pending||pending.status!=='conflict'){
        outbox[id]={record_type:record.record_type,record_key:record.record_key,data:record.data,deleted:false,queued_at:Date.now()};
      }
    }
  });
  if(!canShareLibido){
    Object.keys(snapshot).forEach(id=>{
      if(!id.startsWith('libido:')||current[id]!==undefined)return;
      let previous=null;
      try{previous=JSON.parse(snapshot[id])}catch(error){}
      if(!cloud||!cloud.personRole||!previous||!previous.data||previous.data.role===cloud.personRole)current[id]=snapshot[id];
    });
  }
  Object.keys(snapshot).forEach(id=>{
    if(id.startsWith('libido:')&&!canShareLibido)return;
    if(current[id]!==undefined)return;
    const old=outbox[id];
    const split=id.indexOf(':');
    if(split<1)return;
    const previous=typeof snapshot[id]==='string'?(()=>{try{return JSON.parse(snapshot[id])}catch(error){return null}})():null;
    outbox[id]={record_type:id.slice(0,split),record_key:id.slice(split+1),data:previous&&previous.data&&typeof previous.data==='object'?previous.data:{},deleted:true,queued_at:Date.now()};
  });
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),outbox))throw new Error('Não foi possível gravar a fila local de sincronização.');
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),current))throw new Error('Não foi possível atualizar o estado local da fila de sincronização.');
  return Object.keys(outbox).length;
}
function ccSyncQueueStatus(){
  if(window.CC_SECURE_MODE===true)return {pending:0,networkEnabled:false,pausedForEncryption:true};
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  return {pending:Object.keys(outbox).length,networkEnabled:true};
}


// Transporte remoto preparado, mas executado somente por chamada explícita.
// O pull é armazenado em cache nesta etapa; a mesclagem no estado local virá
// depois de validar os mapeamentos e as regras de conflito.
const CC_SYNC_REVISION_STORAGE='cc-sync-revisions-v1';
const CC_SYNC_REMOTE_STORAGE='cc-sync-remote-v1';
const CC_SYNC_CONFLICT_STORAGE='cc-sync-conflicts-v1';
const CC_SYNC_RESOLUTION_STORAGE='cc-sync-resolutions-v1';
const CC_SYNC_IMPORT_STORAGE='cc-sync-import-approved-v1';

function ccSyncStorageKey(base){
  const cloud=typeof CC_CLOUD_STATE!=='undefined'?CC_CLOUD_STATE:null;
  const linked=!!(cloud&&cloud.phase==='linked'&&cloud.userId&&cloud.coupleId);
  const scope=linked?'linked:'+cloud.userId+':'+cloud.coupleId:'local';
  return base+':'+scope;
}
function ccSyncSuspendCurrentScope(){
  if(!CC_CLOUD_STATE||CC_CLOUD_STATE.phase!=='linked'||!CC_CLOUD_STATE.userId||!CC_CLOUD_STATE.coupleId)return false;
  return ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_IMPORT_STORAGE),{approved:false,suspended_at:Date.now()});
}
function ccSyncImportApproved(){
  return ccSyncReadJson(ccSyncStorageKey(CC_SYNC_IMPORT_STORAGE),{}).approved===true;
}
function ccSyncImportStatus(){
  if(window.CC_SECURE_MODE===true)return {approved:false,available:0,pending:0,pausedForEncryption:true};
  const records=ccSyncBuildRecords(typeof S!=='undefined'?S:{});
  return {approved:ccSyncImportApproved(),available:records.length,pending:ccSyncQueueStatus().pending};
}
async function ccSyncApproveImport(){
  if(window.CC_SECURE_MODE===true)throw new Error('A importação está pausada até a criptografia ponta a ponta ser integrada.');
  if(typeof CC_SYNC_RUNNING!=='undefined'&&CC_SYNC_RUNNING)throw new Error('Aguarde a sincronização em andamento terminar antes de autorizar a importação.');
  const active=await ccSyncRequireMembership();
  ccSyncAssertCurrentLink(active.userId,active.coupleId);
  if(typeof CC_SYNC_RUNNING!=='undefined'&&CC_SYNC_RUNNING)throw new Error('A sincronização começou durante a autorização. Tente novamente.');
  if(ccSyncImportApproved())return {approved:true,pending:ccSyncQueueStatus().pending};
  // A autorização é específica deste aparelho e deste espaço. Preserve
  // outbox, conflitos e snapshot da mesma identidade/espaço para não perder
  // alterações ou exclusões pendentes após uma reconexão.
  const key=ccSyncStorageKey(CC_SYNC_IMPORT_STORAGE);
  if(!ccSyncWriteJson(key,{approved:true,approved_at:Date.now()}))throw new Error('Não foi possível salvar a autorização de importação.');
  const pending=ccSyncQueueState(S);
  return {approved:true,pending};
}

async function ccSyncRequireMembership(){
  if(window.CC_SECURE_MODE===true)throw new Error('A sincronização está pausada até a criptografia ponta a ponta ser integrada.');
  if(!CC_CLOUD_STATE||CC_CLOUD_STATE.phase!=='linked'||!CC_CLOUD_STATE.coupleId||!CC_CLOUD_STATE.userId){
    throw new Error('Vincule este aparelho a um espaço do casal antes de sincronizar.');
  }
  const client=ccSupabase();
  const expectedUserId=CC_CLOUD_STATE.userId,expectedCoupleId=CC_CLOUD_STATE.coupleId;
  const {data,error}=await client.auth.getUser();
  if(error)throw error;
  if(!data||!data.user||data.user.id!==expectedUserId){
    throw new Error('A identidade autenticada mudou. Reconecte este aparelho antes de sincronizar.');
  }
  const membership=await ccFindMembership(client,data.user.id);
  if(CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.userId!==expectedUserId||CC_CLOUD_STATE.coupleId!==expectedCoupleId){
    throw new Error('A sessão ou o vínculo mudou durante a validação. Tente novamente.');
  }
  if(!membership||membership.couple_id!==expectedCoupleId){
    // Suspende a autorização persistente ainda no escopo antigo. Se o
    // armazenamento falhar, mantém o estado vinculado bloqueado para que
    // uma reconexão futura não reutilize silenciosamente a autorização.
    const suspended=typeof ccSyncSuspendCurrentScope==='function'&&ccSyncSuspendCurrentScope();
    if(!suspended){
      CC_CLOUD_STATE={...CC_CLOUD_STATE,syncError:'O vínculo não está ativo e não foi possível suspender a autorização local. A sincronização permanece bloqueada; tente novamente quando o armazenamento estiver disponível.'};
      throw new Error('O vínculo não está mais ativo, mas não foi possível suspender a autorização local. A sincronização foi interrompida.');
    }
    CC_CLOUD_FLOW_ID++;
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'identity',coupleId:'',memberRole:'',slot:null,personRole:null,libidoShareEnabled:false,devices:[],deviceName:'',syncError:'O vínculo deste aparelho não está mais ativo. Os dados locais foram preservados.'};
    setTimeout(()=>{if(typeof render==='function')render()},0);
    throw new Error('O vínculo deste aparelho não está mais ativo. Os dados locais foram preservados.');
  }
  return {client,coupleId:expectedCoupleId,userId:data.user.id};
}
function ccSyncAssertCurrentLink(userId,coupleId){
  if(!CC_CLOUD_STATE||CC_CLOUD_STATE.phase!=='linked'||
    CC_CLOUD_STATE.userId!==userId||CC_CLOUD_STATE.coupleId!==coupleId){
    throw new Error('A sessão ou o vínculo mudou durante a sincronização. Nenhuma resposta antiga será aplicada.');
  }
}
function ccSyncAllowedType(type){
  return Object.values(CC_SYNC_RECORD_TYPES).includes(type);
}
function ccSyncSamePending(outbox,id,pending){
  const current=outbox[id];
  if(!current||!pending||current.queued_at!==pending.queued_at)return false;
  // O horário sozinho não identifica uma versão: duas edições podem ocorrer
  // no mesmo milissegundo enquanto uma requisição remota está em andamento.
  return !!current.deleted===!!pending.deleted&&
    JSON.stringify(current.data||{})===JSON.stringify(pending.data||{});
}
function ccSyncAcknowledge(id,pending,revision){
  const revisionKey=ccSyncStorageKey(CC_SYNC_REVISION_STORAGE);
  if(Number.isInteger(Number(revision))&&Number(revision)>0){
    const revisions=ccSyncReadJson(revisionKey,{});
    revisions[id]=Number(revision);
    if(!ccSyncWriteJson(revisionKey,revisions))throw new Error('O servidor confirmou o registro, mas não foi possível salvar a revisão local. A pendência foi preservada.');
  }
  const outboxKey=ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE);
  const outbox=ccSyncReadJson(outboxKey,{});
  if(!ccSyncSamePending(outbox,id,pending))return;
  delete outbox[id];
  if(!ccSyncWriteJson(outboxKey,outbox))throw new Error('O servidor confirmou o registro, mas não foi possível atualizar a fila local. A pendência será reconciliada na próxima sincronização.');
}
function ccSyncMarkConflict(id,pending,remote,reason){
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  if(!ccSyncSamePending(outbox,id,pending))return;
  const conflicts=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE),{});
  conflicts[id]={record_type:pending.record_type,record_key:pending.record_key,local:pending,remote:remote||null,reason:String(reason||'revision_conflict'),detected_at:Date.now()};
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE),conflicts))throw new Error('Não foi possível salvar o conflito local; a pendência foi preservada.');
  outbox[id].status='conflict';outbox[id].conflict_at=Date.now();
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),outbox))throw new Error('O conflito foi salvo, mas não foi possível atualizar o status da fila. Ele será reconciliado na próxima sincronização.');
}
async function ccSyncFetchOne(client,coupleId,pending){
  const {data,error}=await client.from('couple_records')
    .select('record_type,record_key,data,revision,deleted_at,updated_at')
    .eq('couple_id',coupleId).eq('record_type',pending.record_type)
    .eq('record_key',pending.record_key).maybeSingle();
  if(error)throw error;
  return data||null;
}
async function ccSyncPush(){
  if(window.CC_SECURE_MODE===true)throw new Error('A sincronização está pausada até a criptografia ponta a ponta ser integrada. Os dados permanecem protegidos neste aparelho.');
  const {client,coupleId,userId}=await ccSyncRequireMembership();
  ccSyncAssertCurrentLink(userId,coupleId);
  if(!ccSyncImportApproved())return {sent:0,conflicts:0,failed:0,skipped:ccSyncQueueStatus().pending,awaitingImportApproval:true};
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  const ids=Object.keys(outbox),results={sent:0,conflicts:0,failed:0,skipped:0};
  for(const id of ids){
    const pending=outbox[id];
    if(!pending||!ccSyncAllowedType(pending.record_type)||typeof pending.record_key!=='string'||!pending.record_key){
      results.skipped++;continue;
    }
    if(pending.status==='conflict'){results.conflicts++;continue}
    const queuedAt=pending.queued_at;
    try{
      const remote=await ccSyncFetchOne(client,coupleId,pending);
      ccSyncAssertCurrentLink(userId,coupleId);
      const safeData=ccSyncSafeRemoteData(pending.record_type,pending.data);
      if(!safeData&&!pending.deleted){results.skipped++;continue}
      const payload={data:safeData||{},deleted_at:pending.deleted?new Date(queuedAt||Date.now()).toISOString():null};
      if(!remote){
        if(pending.deleted){ccSyncAcknowledge(id,pending,0);results.sent++;continue}
        const {data,error}=await client.from('couple_records')
          .insert({couple_id:coupleId,record_type:pending.record_type,record_key:pending.record_key,data:payload.data})
          .select('revision').maybeSingle();
        ccSyncAssertCurrentLink(userId,coupleId);
        if(!error&&data){
          ccSyncAcknowledge(id,pending,data.revision);results.sent++;continue;
        }
        const latest=await ccSyncFetchOne(client,coupleId,pending);
        ccSyncAssertCurrentLink(userId,coupleId);
        if(latest){
          const latestData=ccSyncSafeRemoteData(pending.record_type,latest.data);
          if(!latest.deleted_at&&JSON.stringify(latestData)===JSON.stringify(payload.data)){
            ccSyncAcknowledge(id,pending,latest.revision);results.sent++;
          }else{
            ccSyncMarkConflict(id,pending,latest,'insert_race');results.conflicts++;
          }
        }else{if(error)throw error;throw new Error('O servidor não confirmou a criação do registro.');}
        continue;
      }
      const localData=JSON.stringify(remote.data||{})===JSON.stringify(payload.data);
      const localDeleted=!!remote.deleted_at===!!payload.deleted_at;
      if(localData&&localDeleted){
        ccSyncAcknowledge(id,pending,remote.revision);results.sent++;continue;
      }
      const knownRevisions=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_REVISION_STORAGE),{});
      const expectedRevision=Number(knownRevisions[id]);
      if(!Number.isInteger(expectedRevision)||expectedRevision<1||expectedRevision!==Number(remote.revision)){
        ccSyncMarkConflict(id,pending,remote,'remote_changed_since_last_pull');results.conflicts++;continue;
      }
      const {data,error}=await client.from('couple_records')
        .update(payload)
        .eq('couple_id',coupleId)
        .eq('record_type',pending.record_type)
        .eq('record_key',pending.record_key)
        .eq('revision',expectedRevision)
        .select('revision').maybeSingle();
      ccSyncAssertCurrentLink(userId,coupleId);
      if(error)throw error;
      if(!data){
        const latest=await ccSyncFetchOne(client,coupleId,pending);
        ccSyncAssertCurrentLink(userId,coupleId);
        ccSyncMarkConflict(id,pending,latest,'revision_conflict');results.conflicts++;continue;
      }
      ccSyncAcknowledge(id,pending,data.revision);results.sent++;
    }catch(error){
      if(!CC_CLOUD_STATE||CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.userId!==userId||CC_CLOUD_STATE.coupleId!==coupleId)throw error;
      results.failed++;
      const current=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
      if(current[id]&&current[id].queued_at===queuedAt){
        current[id].last_error=String(error&&error.message?error.message:'Falha de sincronização').slice(0,240);
        current[id].last_attempt=Date.now();
        ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),current);
      }
    }
  }
  return results;
}
async function ccSyncPull(){
  if(window.CC_SECURE_MODE===true)throw new Error('A sincronização está pausada até a criptografia ponta a ponta ser integrada. Os dados permanecem protegidos neste aparelho.');
  const {client,coupleId,userId}=await ccSyncRequireMembership();
  ccSyncAssertCurrentLink(userId,coupleId);
  const types=Object.values(CC_SYNC_RECORD_TYPES);
  const rows=[];
  for(let offset=0;;offset+=500){
    const {data,error}=await client.from('couple_records')
      .select('record_type,record_key,data,revision,deleted_at,updated_at')
      .eq('couple_id',coupleId).in('record_type',types)
      .order('updated_at',{ascending:true}).range(offset,offset+499);
    if(error)throw error;
    ccSyncAssertCurrentLink(userId,coupleId);
    const page=Array.isArray(data)?data:[];
    rows.push(...page);
    if(page.length<500)break;
  }
  const remote={};
  const revisions=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_REVISION_STORAGE),{});
  const keys=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),{});
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  const snapshot=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),{});
  const localRecords=ccSyncBuildRecords(typeof S!=='undefined'?S:{});
  const localById={};
  localRecords.forEach(record=>localById[ccSyncRecordId(record)]=JSON.stringify(record));
  ccSyncAssertCurrentLink(userId,coupleId);
  rows.forEach(row=>{
    if(!ccSyncAllowedType(row.record_type)||typeof row.record_key!=='string')return;
    const id=row.record_type+':'+row.record_key;
    remote[id]=row;
    // Não avance a revisão-base enquanto houver uma alteração local ainda
    // não confirmada. Também detecta alterações/exclusões locais que ainda
    // não chegaram à outbox, para que o push não sobrescreva a versão remota.
    const localChanged=Object.prototype.hasOwnProperty.call(snapshot,id)
      ? snapshot[id]!==localById[id]
      : Object.prototype.hasOwnProperty.call(localById,id);
    if(!outbox[id]&&!localChanged&&Number.isInteger(Number(row.revision))&&Number(row.revision)>0){
      revisions[id]=Number(row.revision);
    }
    const recordData=row.data&&typeof row.data==='object'?row.data:{};
    if(row.record_type==='mood'&&ccSyncDate(recordData.date))keys['ck:'+recordData.date]=row.record_key;
    if(row.record_type==='cycle_history'&&ccSyncDate(recordData.date))keys['hist:'+recordData.date]=row.record_key;
    if(row.record_type==='libido'&&ccSyncDate(recordData.date)&&['ela','ele'].includes(recordData.role))keys['lib:'+recordData.role+':'+recordData.date]=row.record_key;
  });
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),keys))throw new Error('Não foi possível atualizar as chaves remotas recebidas.');
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_REVISION_STORAGE),revisions))throw new Error('Não foi possível salvar as revisões recebidas.');
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_REMOTE_STORAGE),remote))throw new Error('Não foi possível salvar a cópia remota recebida.');
  return {received:Object.keys(remote).length,deleted:rows.filter(row=>!!row.deleted_at).length};
}

function ccSyncSafeRemoteData(type,data){
  if(!data||typeof data!=='object'||Array.isArray(data))return null;
  const out={};
  const text=(key,max)=>{if(typeof data[key]==='string')out[key]=data[key].slice(0,max)};
  const bool=key=>{if(typeof data[key]==='boolean')out[key]=data[key]};
  const num=(key,min,max)=>{if(Number.isInteger(Number(data[key]))&&Number(data[key])>=min&&Number(data[key])<=max)out[key]=Number(data[key])};
  const strings=key=>{if(Array.isArray(data[key]))out[key]=data[key].filter(x=>typeof x==='string').slice(0,20).map(x=>x.slice(0,80))};
  if(type==='alert'||type==='wellbeing'){
    strings('sint');num('lvl',0,3);text('note',2000);text('date',10);text('time',5);bool('seen');
    if(type==='wellbeing'){strings('mot');strings('need')}
  }else if(type==='note'){
    text('from',3);text('txt',500);text('date',10);text('time',5);bool('seen');
    if(!['ela','ele'].includes(out.from)||!out.txt)return null;
  }else if(type==='idea'){
    text('c',3);text('ti',60);text('note',120);text('who',40);bool('done');
    if(!['fil','lug','pre','com','out'].includes(out.c)||!out.ti)return null;
  }else if(type==='mood'){
    text('date',10);num('value',1,5);
  }else if(type==='cycle_history'){
    text('date',10);
  }else if(type==='libido'){
    text('date',10);text('role',3);num('value',1,5);
    if(!['ela','ele'].includes(out.role))return null;
  }else return null;
  if(out.date!==undefined&&!ccSyncDate(out.date))return null;
  if(out.time!==undefined&&!/^([01]\d|2[0-3]):[0-5]\d$/.test(out.time))return null;
  return out;
}
function ccSyncApplyRemote(state){
  if(window.CC_SECURE_MODE===true)throw new Error('A aplicação de dados remotos está bloqueada até a criptografia ponta a ponta ser integrada.');
  if(!state||typeof state!=='object')throw new Error('Estado local indisponível para aplicar a sincronização.');
  const remote=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_REMOTE_STORAGE),{});
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  const keys=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),{});
  const arrayTypes={alert:['alerts','alerts'],wellbeing:['me','me'],note:['rec','rec'],idea:['ideas','ideas']};
  const cloud=typeof CC_CLOUD_STATE!=='undefined'?CC_CLOUD_STATE:null;
  const participantRole=cloud&&cloud.phase==='linked'&&cloud.personRole===state.role?cloud.personRole:null;
  const sharingEnabled=!!(cloud&&cloud.phase==='linked'&&cloud.personRole===state.role&&cloud.libidoShareEnabled===true);
  const previousSnapshot=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),{});
  const currentKeys=()=>{
    const records=ccSyncBuildRecords(state),map={};
    records.forEach(record=>map[ccSyncRecordId(record)]=JSON.stringify(record));
    return map;
  };
  Object.entries(remote).forEach(([id,row])=>{
    if(!row||!ccSyncAllowedType(row.record_type)||typeof row.record_key!=='string')return;
    if(outbox[id])return;
    const type=row.record_type,deleted=!!row.deleted_at;
    if(arrayTypes[type]){
      const [stateKey,scope]=arrayTypes[type];
      const list=Array.isArray(state[stateKey])?state[stateKey]:(state[stateKey]=[]);
      const local=list.find(item=>{
        if(!item||typeof item!=='object')return false;
        const legacy=item._ccSyncId||item.id;
        if(legacy===undefined||legacy===null)return false;
        const mapped=keys[scope+':'+String(legacy)];
        return mapped===row.record_key||String(legacy)===row.record_key;
      });
      if(deleted){
        if(local)state[stateKey]=list.filter(item=>item!==local);
        return;
      }
      const data=ccSyncSafeRemoteData(type,row.data);
      if(!data)return;
      keys[scope+':'+row.record_key]=row.record_key;
      if(local){
        const idValue=local.id;
        Object.assign(local,data,{_ccSyncId:row.record_key});
        if(idValue!==undefined)local.id=idValue;
      }else{
        list.push(Object.assign({id:row.record_key,_ccSyncId:row.record_key},data));
      }
    }else if(type==='mood'){
      const data=ccSyncSafeRemoteData(type,row.data)||{};
      if(deleted){const date=data.date||Object.keys(keys).find(key=>key.startsWith('ck:')&&keys[key]===row.record_key)?.slice(3);if(date)delete state.ck[date];}
      else if(data.date&&data.value)state.ck[data.date]=data.value;
    }else if(type==='cycle_history'){
      const data=ccSyncSafeRemoteData(type,row.data)||{};
      if(deleted){const date=data.date||Object.keys(keys).find(key=>key.startsWith('hist:')&&keys[key]===row.record_key)?.slice(5);if(date)state.hist=(Array.isArray(state.hist)?state.hist:[]).filter(value=>value!==date);}
      else if(data.date&&!state.hist.includes(data.date))state.hist.push(data.date);
    }else if(type==='libido'){
      const data=ccSyncSafeRemoteData(type,row.data)||{};
      if(!sharingEnabled&&(!participantRole||data.role===participantRole))return;
      if(!state.lib||typeof state.lib!=='object'||Array.isArray(state.lib))state.lib={};
      if(deleted){let date=data.date,role=data.role;if(!date||!role){const entry=Object.entries(keys).find(([key,value])=>key.startsWith('lib:')&&value===row.record_key);if(entry){const parts=entry[0].split(':');role=parts[1];date=parts.slice(2).join(':')}}if(date&&role&&state.lib[date]){delete state.lib[date][role];if(!Object.keys(state.lib[date]).length)delete state.lib[date]}}
      else{state.lib[data.date]=state.lib[data.date]||{};state.lib[data.date][data.role]=data.value}
    }
  });
  if(typeof initializeState==='function'&&typeof today==='function'&&typeof iso==='function')initializeState(state,today,iso);
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),keys))throw new Error('Não foi possível atualizar as chaves locais.');
  ccSyncPrepareState(state);
  const snapshot=currentKeys();
  if(!sharingEnabled){
    Object.keys(previousSnapshot).forEach(id=>{
      if(!id.startsWith('libido:')||snapshot[id]!==undefined)return;
      let previous=null;
      try{previous=JSON.parse(previousSnapshot[id])}catch(error){}
      if(!participantRole||!previous||!previous.data||previous.data.role===participantRole)snapshot[id]=previousSnapshot[id];
    });
  }
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),snapshot))throw new Error('Não foi possível atualizar a referência local da sincronização.');
  try{localStorage.setItem('ciclo-v1',JSON.stringify(state))}
  catch(error){throw new Error('Não foi possível salvar os registros recebidos neste aparelho.')}
  return {applied:Object.keys(remote).length,pending:Object.keys(outbox).length};
}
function ccSyncReconcileDateQueue(){
  const keys=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),{});
  const snapshot=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),{});
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  const remote=Object.values(ccSyncReadJson(ccSyncStorageKey(CC_SYNC_REMOTE_STORAGE),{}));
  const hasRemote=(type,date,role)=>remote.some(row=>{
    if(!row||row.record_type!==type||!row.data||row.data.date!==date)return false;
    return type!=='libido'||row.data.role===role;
  });
  Object.keys(keys).forEach(scope=>{
    let match=scope.match(/^ck:(\d{4}-\d{2}-\d{2})$/);
    if(match&&!hasRemote('mood',match[1]))keys[scope]='cc1:mood:all:'+match[1];
    match=scope.match(/^hist:(\d{4}-\d{2}-\d{2})$/);
    if(match&&!hasRemote('cycle_history',match[1]))keys[scope]='cc1:cycle_history:all:'+match[1];
    match=scope.match(/^lib:(ela|ele):(\d{4}-\d{2}-\d{2})$/);
    if(match&&!hasRemote('libido',match[2],match[1]))keys[scope]='cc1:libido:'+match[1]+':'+match[2];
  });
  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_KEYS_STORAGE),keys))throw new Error('Não foi possível atualizar as chaves determinísticas.');
  const scopeFor=record=>{
    if(!record||!record.data||!ccSyncDate(record.data.date))return '';
    if(record.record_type==='mood')return 'ck:'+record.data.date;
    if(record.record_type==='cycle_history')return 'hist:'+record.data.date;
    if(record.record_type==='libido'&&['ela','ele'].includes(record.data.role))return 'lib:'+record.data.role+':'+record.data.date;
    return '';
  };
  const remap=(collection,isOutbox)=>{
    Object.keys(collection).forEach(oldId=>{
      const entry=collection[oldId];
      let record=null;
      if(isOutbox){
        if(entry&&typeof entry==='object')record={record_type:entry.record_type,record_key:entry.record_key,data:entry.data};
      }else if(typeof entry==='string'){
        try{record=JSON.parse(entry)}catch(error){record=null}
      }
      const scope=scopeFor(record),remoteKey=scope?keys[scope]:null;
      if(!remoteKey||!record||!record.record_key||record.record_key===remoteKey)return;
      const newId=record.record_type+':'+remoteKey;
      record.record_key=remoteKey;
      if(isOutbox){
        const migrated={...entry,record_key:remoteKey};
        const existing=collection[newId];
        if(!existing||Number(migrated.queued_at)>=Number(existing.queued_at))collection[newId]=migrated;
      }else{
        collection[newId]=JSON.stringify(record);
      }
      delete collection[oldId];
    });
  };
  remap(snapshot,false);
  remap(outbox,true);

  // Para registros por data, o estado atual do aparelho é a fonte local
  // canônica. Uma colisão entre chaves legadas não pode ressuscitar uma
  // versão antiga que já foi substituída no estado principal.
  const currentRecords=ccSyncBuildRecords(S);
  currentRecords.forEach(record=>{
    if(!['mood','cycle_history','libido'].includes(record.record_type))return;
    const id=ccSyncRecordId(record),serialized=JSON.stringify(record);
    const previousSnapshot=snapshot[id];
    const pending=outbox[id];
    if(previousSnapshot!==serialized||(pending&&(pending.deleted||JSON.stringify(pending.data||{})!==JSON.stringify(record.data||{})))){
      outbox[id]={
        record_type:record.record_type,
        record_key:record.record_key,
        data:record.data,
        deleted:false,
        queued_at:Date.now()
      };
    }
    snapshot[id]=serialized;
  });

  if(!ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_SNAPSHOT_STORAGE),snapshot)||
     !ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),outbox)){
    throw new Error('Não foi possível reconciliar as chaves antigas da fila local.');
  }
  return {snapshot:Object.keys(snapshot).length,pending:Object.keys(outbox).length};
}

async function ccSyncRun(){
  if(window.CC_SECURE_MODE===true)return {paused:true,reason:'end_to_end_encryption_pending'};
  if(CC_SYNC_RUNNING)return {skipped:true,pending:ccSyncQueueStatus().pending};
  CC_SYNC_RUNNING=true;
  try{
    const active=await ccSyncRequireMembership();
    ccSyncAssertCurrentLink(active.userId,active.coupleId);
    ccSyncRecoverResolutions();
    ccSyncAssertCurrentLink(active.userId,active.coupleId);
    // Descobre chaves legadas antes de enfileirar novos registros por data.
    const initialPull=await ccSyncPull();
    ccSyncAssertCurrentLink(active.userId,active.coupleId);
    const reconciled=ccSyncReconcileDateQueue();
    ccSyncQueueState(S);
    const pushed=await ccSyncPush();
    ccSyncAssertCurrentLink(active.userId,active.coupleId);
    const pulled=await ccSyncPull();
    ccSyncAssertCurrentLink(active.userId,active.coupleId);
    // Não substitui o DOM enquanto a pessoa estiver digitando em um campo.
    // A aplicação dos dados remotos fica para a próxima tentativa após o foco sair.
    if(ccSyncHasActiveEditor()){
      CC_SYNC_RENDER_PENDING=true;
      return {initialPull,reconciled,pushed,pulled,applied:{deferred:true},pending:ccSyncQueueStatus().pending};
    }
    const beforeApply=JSON.stringify(S);
    const applied=ccSyncApplyRemote(S);
    const stateChanged=JSON.stringify(S)!==beforeApply;
    CC_SYNC_RENDER_PENDING=false;
    if(stateChanged&&typeof render==='function')render();
    return {initialPull,reconciled,pushed,pulled,applied,stateChanged,pending:ccSyncQueueStatus().pending};
  }finally{
    CC_SYNC_RUNNING=false;
    if(CC_SYNC_RENDER_PENDING&&!ccSyncHasActiveEditor()&&typeof CC_SYNC_POLL_TICK==='function'){
      setTimeout(()=>{if(CC_SYNC_RENDER_PENDING&&!ccSyncHasActiveEditor()&&typeof CC_SYNC_POLL_TICK==='function')CC_SYNC_POLL_TICK()},0);
    }
  }
}

function ccSyncConflicts(){
  if(window.CC_SECURE_MODE===true)return [];
  return Object.entries(ccSyncReadJson(ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE),{}));
}
function ccSyncRecoverResolutions(){
  const journalKey=ccSyncStorageKey(CC_SYNC_RESOLUTION_STORAGE);
  const journal=ccSyncReadJson(journalKey,{});
  for(const [id,operation] of Object.entries(journal)){
    if(!operation||!['local','remote'].includes(operation.choice)||!operation.conflict)throw new Error('A operação de resolução local está inválida e foi preservada para recuperação.');
    const conflictsKey=ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE);
    const outboxKey=ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE);
    const revisionsKey=ccSyncStorageKey(CC_SYNC_REVISION_STORAGE);
    const conflicts=ccSyncReadJson(conflictsKey,{});
    const outbox=ccSyncReadJson(outboxKey,{});
    const revisions=ccSyncReadJson(revisionsKey,{});
    if(operation.choice==='remote'){
      if(!operation.conflict.remote)throw new Error('A versão remota necessária para recuperar o conflito não está disponível.');
      if(!ccSyncImportApproved())throw new Error('Autorize novamente a importação neste aparelho antes de recuperar a versão remota. A resolução foi preservada.');
      // Protege edições locais independentes antes de aplicar a versão escolhida.
      ccSyncQueueState(S);
      const remoteKey=ccSyncStorageKey(CC_SYNC_REMOTE_STORAGE);
      const remote=ccSyncReadJson(remoteKey,{});
      remote[id]=operation.conflict.remote;
      if(!ccSyncWriteJson(remoteKey,remote))throw new Error('Não foi possível recuperar a versão remota do conflito.');
      const revision=Number(operation.conflict.remote.revision);
      if(Number.isInteger(revision)&&revision>0)revisions[id]=revision;
      if(!ccSyncWriteJson(revisionsKey,revisions))throw new Error('Não foi possível recuperar a revisão do conflito.');
      // Releia a fila: ccSyncQueueState pode ter acabado de preservar outras
      // edições locais. Não grave sobre essa versão com o objeto antigo.
      const latestOutbox=ccSyncReadJson(outboxKey,{});
      delete latestOutbox[id];
      if(!ccSyncWriteJson(outboxKey,latestOutbox))throw new Error('Não foi possível concluir a fila da resolução remota.');
      ccSyncApplyRemote(S);
    }else{
      const revision=Number(operation.conflict.remote&&operation.conflict.remote.revision);
      if(Number.isInteger(revision)&&revision>0)revisions[id]=revision;
      else delete revisions[id];
      if(!outbox[id])throw new Error('A pendência local necessária para recuperar o conflito não foi encontrada.');
      outbox[id].status='queued';
      delete outbox[id].conflict_at;
      delete outbox[id].last_error;
      if(!ccSyncWriteJson(revisionsKey,revisions))throw new Error('Não foi possível recuperar a revisão-base do conflito.');
      if(!ccSyncWriteJson(outboxKey,outbox))throw new Error('Não foi possível reativar a pendência local do conflito.');
    }
    delete conflicts[id];
    if(!ccSyncWriteJson(conflictsKey,conflicts))throw new Error('A resolução foi aplicada, mas não foi possível atualizar a lista de conflitos.');
    delete journal[id];
    if(!ccSyncWriteJson(journalKey,journal))throw new Error('A resolução foi aplicada, mas o marcador de recuperação permanece salvo.');
  }
}
function ccSyncResolveConflict(id,choice){
  if(window.CC_SECURE_MODE===true)throw new Error('A resolução de conflitos está pausada até a criptografia ponta a ponta ser integrada.');
  if(choice!=='local'&&choice!=='remote')throw new Error('Escolha de resolução inválida.');
  const conflicts=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE),{});
  const conflict=conflicts[id];
  if(!conflict)throw new Error('Este conflito já foi resolvido ou não existe.');
  const outbox=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_OUTBOX_STORAGE),{});
  if(!outbox[id])throw new Error('A alteração local pendente não foi encontrada.');
  if(choice==='remote'&&!conflict.remote)throw new Error('A versão remota mais recente não está disponível. Sincronize novamente antes de escolher.');
  const journalKey=ccSyncStorageKey(CC_SYNC_RESOLUTION_STORAGE);
  const journal=ccSyncReadJson(journalKey,{});
  journal[id]={choice,conflict};
  if(!ccSyncWriteJson(journalKey,journal))throw new Error('Não foi possível registrar a operação de resolução. O conflito continua preservado.');
  ccSyncRecoverResolutions();
  const remaining=ccSyncReadJson(ccSyncStorageKey(CC_SYNC_CONFLICT_STORAGE),{});
  return {choice,remaining:Object.keys(remaining).length};
}

let CC_SYNC_POLL_TIMER=null,CC_SYNC_POLL_COUPLE='',CC_SYNC_RUNNING=false,CC_SYNC_POLL_TICK=null,CC_SYNC_VISIBILITY_BOUND=false,CC_SYNC_ONLINE_BOUND=false,CC_SYNC_FOCUS_BOUND=false,CC_SYNC_RETRY_ONLINE=false,CC_SYNC_RENDER_PENDING=false;
function ccSyncHasActiveEditor(){
  const active=document.activeElement,root=document.getElementById('app');
  return !!(active&&root&&root.contains(active)&&active.matches('input,textarea,select,[contenteditable="true"]'));
}
function ccSyncEnsurePolling(){
  if(window.CC_SECURE_MODE===true)return;
  const linked=CC_CLOUD_STATE&&CC_CLOUD_STATE.phase==='linked'&&CC_CLOUD_STATE.coupleId&&typeof S!=='undefined'&&S.setup&&S.role;
  if(!linked){
    if(CC_SYNC_POLL_TIMER!==null)clearInterval(CC_SYNC_POLL_TIMER);
    CC_SYNC_POLL_TIMER=null;CC_SYNC_POLL_COUPLE='';CC_SYNC_POLL_TICK=null;
    return;
  }
  if(CC_SYNC_POLL_TIMER!==null&&CC_SYNC_POLL_COUPLE===CC_CLOUD_STATE.coupleId)return;
  if(CC_SYNC_POLL_TIMER!==null)clearInterval(CC_SYNC_POLL_TIMER);
  CC_SYNC_POLL_COUPLE=CC_CLOUD_STATE.coupleId;
  const tick=async()=>{
    if(document.hidden||CC_SYNC_RUNNING||CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.coupleId!==CC_SYNC_POLL_COUPLE)return;
    const runCouple=CC_CLOUD_STATE.coupleId,runUser=CC_CLOUD_STATE.userId;
    const stillSameLink=()=>CC_CLOUD_STATE.phase==='linked'&&
      CC_CLOUD_STATE.coupleId===runCouple&&CC_CLOUD_STATE.userId===runUser;
    try{
      const result=await ccSyncRun();
      // Uma resposta atrasada nunca deve atualizar o painel de outro vínculo.
      if(!stillSameLink())return;
      if(result&&!result.skipped){
        CC_CLOUD_STATE={...CC_CLOUD_STATE,syncResult:result,syncError:''};
        if(typeof render==='function'&&tab==='cfg'&&!ccSyncHasActiveEditor())render();
      }
    }catch(error){
      if(!stillSameLink())return;
      CC_CLOUD_STATE={...CC_CLOUD_STATE,syncError:error&&error.message?error.message:'Falha na sincronização automática.'};
      if(typeof render==='function'&&tab==='cfg')render();
    }finally{
      // Se a internet voltou enquanto uma tentativa anterior ainda terminava,
      // agenda uma nova tentativa assim que a trava de concorrência for liberada.
      if(CC_SYNC_RETRY_ONLINE){
        CC_SYNC_RETRY_ONLINE=false;
        if(!document.hidden&&stillSameLink()){
          setTimeout(()=>{if(typeof CC_SYNC_POLL_TICK==='function')CC_SYNC_POLL_TICK()},0);
        }
      }
    }
  };
  CC_SYNC_POLL_TICK=tick;
  if(!CC_SYNC_VISIBILITY_BOUND){
    document.addEventListener('visibilitychange',()=>{
      if(!document.hidden&&typeof CC_SYNC_POLL_TICK==='function')CC_SYNC_POLL_TICK();
    });
    CC_SYNC_VISIBILITY_BOUND=true;
  }
  if(!CC_SYNC_ONLINE_BOUND){
    window.addEventListener('online',()=>{
      if(CC_SYNC_RUNNING){CC_SYNC_RETRY_ONLINE=true;return}
      if(typeof CC_SYNC_POLL_TICK==='function')CC_SYNC_POLL_TICK();
    });
    CC_SYNC_ONLINE_BOUND=true;
  }
  if(!CC_SYNC_FOCUS_BOUND){
    document.addEventListener('focusout',()=>{
      if(!CC_SYNC_RENDER_PENDING)return;
      setTimeout(()=>{
        if(CC_SYNC_RENDER_PENDING&&!ccSyncHasActiveEditor()&&typeof CC_SYNC_POLL_TICK==='function')CC_SYNC_POLL_TICK();
      },300);
    });
    CC_SYNC_FOCUS_BOUND=true;
  }
  CC_SYNC_POLL_TIMER=setInterval(tick,45000);
  tick();
}
