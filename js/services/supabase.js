const CC_SUPABASE_URL="https://ffnyzxehgqbmwcxmsydu.supabase.co";
const CC_SUPABASE_KEY="sb_publishable_B-5DFiz9dZOwf7s9JVnLjg_wzyRg88Q";
let CC_SUPABASE_CLIENT=null;
let CC_SUPABASE_AUTH_SUBSCRIPTION=null;
let CC_CLOUD_FLOW_ID=0;
let CC_TURNSTILE_WIDGET=null;
let CC_TURNSTILE_PENDING=null;
const CC_TURNSTILE_SITEKEY='0x4AAAAAAGyHNJuZLZBkTG6z';

function ccTurnstileGetToken(){
  if(CC_TURNSTILE_PENDING)return Promise.reject(new Error('Já existe uma verificação de segurança em andamento.'));
  return new Promise((resolve,reject)=>{
    CC_TURNSTILE_PENDING={resolve,reject};
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'captcha',error:''};
    if(typeof render==='function')render();
    else{
      CC_TURNSTILE_PENDING=null;
      reject(new Error('Não foi possível abrir a verificação de segurança.'));
    }
  });
}

function ccTurnstileMount(){
  if(CC_CLOUD_STATE.phase!=='captcha'||!CC_TURNSTILE_PENDING||CC_TURNSTILE_WIDGET!==null)return;
  const host=document.getElementById('cc-turnstile');
  if(!host)return;
  if(!window.turnstile||typeof window.turnstile.render!=='function'){
    const pending=CC_TURNSTILE_PENDING;
    CC_TURNSTILE_PENDING=null;
    pending.reject(new Error('O serviço de verificação não carregou. Verifique sua conexão e tente novamente.'));
    return;
  }
  try{
    CC_TURNSTILE_WIDGET=window.turnstile.render(host,{
      sitekey:CC_TURNSTILE_SITEKEY,
      theme:'auto',
      callback(token){
        if(!token||!CC_TURNSTILE_PENDING)return;
        const pending=CC_TURNSTILE_PENDING;
        CC_TURNSTILE_PENDING=null;
        pending.resolve(token);
      },
      'expired-callback'(){
        if(CC_TURNSTILE_WIDGET!==null&&window.turnstile)window.turnstile.reset(CC_TURNSTILE_WIDGET);
      },
      'error-callback'(){
        if(!CC_TURNSTILE_PENDING)return;
        const pending=CC_TURNSTILE_PENDING;
        CC_TURNSTILE_PENDING=null;
        ccTurnstileRemove();
        pending.reject(new Error('A verificação falhou. Tente novamente.'));
      }
    });
  }catch(error){
    const pending=CC_TURNSTILE_PENDING;
    CC_TURNSTILE_PENDING=null;
    pending.reject(new Error('Não foi possível iniciar a verificação de segurança. Tente novamente.'));
  }
}

function ccTurnstileRemove(){
  if(CC_TURNSTILE_WIDGET!==null&&window.turnstile&&typeof window.turnstile.remove==='function'){
    try{window.turnstile.remove(CC_TURNSTILE_WIDGET)}catch(error){}
  }
  CC_TURNSTILE_WIDGET=null;
}

let CC_CLOUD_STATE={phase:'idle',userId:'',isAnonymous:false,coupleId:'',memberRole:'',slot:null,personRole:null,libidoShareEnabled:false,error:'',invite:null,requests:[],requestStatus:'',requestId:'',joinInput:'',deviceName:'',devices:[],cryptoKeyFingerprint:'',partnerCryptoFingerprint:'',cryptoKeyStatus:'',cryptoKeyBusy:false,cloudBackupBusy:false,cloudBackupStatus:''};

function ccSupabase(){
  if(CC_SUPABASE_CLIENT)return CC_SUPABASE_CLIENT;
  if(!window.supabase||typeof window.supabase.createClient!=='function'){
    throw new Error('Não foi possível carregar o serviço de conexão. Verifique sua internet e tente novamente.');
  }
  CC_SUPABASE_CLIENT=window.supabase.createClient(CC_SUPABASE_URL,CC_SUPABASE_KEY,{
    auth:{
      persistSession:true,
      autoRefreshToken:true,
      detectSessionInUrl:true,
      storageKey:'central-de-casal-auth-v1'
    }
  });
  if(!CC_SUPABASE_AUTH_SUBSCRIPTION){
    const {data}=CC_SUPABASE_CLIENT.auth.onAuthStateChange((event,session)=>{
      const signedOut=event==='SIGNED_OUT';
      const identityChanged=event==='SIGNED_IN'&&CC_CLOUD_STATE.phase==='linked'&&
        !!CC_CLOUD_STATE.userId&&!!session&&!!session.user&&session.user.id!==CC_CLOUD_STATE.userId;
      if(!signedOut&&!identityChanged)return;
      // Uma sessão encerrada ou substituída invalida o vínculo mantido apenas em memória.
      CC_CLOUD_FLOW_ID++;
      CC_CLOUD_STATE={
        ...CC_CLOUD_STATE,
        phase:'idle',userId:'',isAnonymous:false,coupleId:'',memberRole:'',
        slot:null,personRole:null,libidoShareEnabled:false,invite:null,requests:[],requestStatus:'',requestId:'',
        devices:[],deviceName:'',syncResult:null,syncError:'',cryptoKeyFingerprint:'',partnerCryptoFingerprint:'',cryptoKeyStatus:'',cryptoKeyBusy:false,error:'',
        joinInput:CC_CLOUD_STATE.joinInput||''
      };
      // Sai do callback do Auth antes de renderizar e iniciar qualquer consulta.
      setTimeout(()=>{if(typeof render==='function')render()},0);
    });
    CC_SUPABASE_AUTH_SUBSCRIPTION=data&&data.subscription?data.subscription:null;
  }
  return CC_SUPABASE_CLIENT;
}

async function ccFindMembership(client,userId){
  const {data,error}=await client
    .from('couple_members')
    .select('couple_id,member_role,slot,person_role,libido_share_enabled')
    .eq('user_id',userId)
    .is('revoked_at',null)
    .limit(1);
  if(error)throw error;
  return data&&data.length?data[0]:null;
}

function ccApplyMembershipState(membership){
  return {
    coupleId:membership?membership.couple_id:'',
    memberRole:membership?membership.member_role:'',
    slot:membership?membership.slot:null,
    personRole:membership&&['ela','ele'].includes(membership.person_role)?membership.person_role:null,
    libidoShareEnabled:!!(membership&&membership.libido_share_enabled===true)
  };
}

async function ccSaveMySharingSettings(personRole,libidoShareEnabled){
  if(CC_CLOUD_STATE.phase!=='linked'||!CC_CLOUD_STATE.userId)throw new Error('Conecte este aparelho a um espaço do casal primeiro.');
  if(typeof CC_SYNC_RUNNING!=='undefined'&&CC_SYNC_RUNNING)throw new Error('Aguarde a sincronização terminar antes de alterar o compartilhamento.');
  if(personRole!=='ela'&&personRole!=='ele')throw new Error('Confirme se este aparelho representa ela ou ele.');
  if(typeof S!=='undefined'&&S.role!==personRole)throw new Error('A identificação do servidor não corresponde ao perfil configurado neste aparelho. O compartilhamento de libido ficará bloqueado até corrigir essa configuração.');
  if(typeof libidoShareEnabled!=='boolean')throw new Error('Escolha se deseja ou não compartilhar os registros de libido.');
  const userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  const client=ccSupabase();
  const {data,error}=await client.rpc('set_my_couple_sharing',{
    p_person_role:personRole,
    p_libido_share_enabled:libidoShareEnabled
  });
  if(error)throw error;
  if(CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.userId!==userId||CC_CLOUD_STATE.coupleId!==coupleId){
    throw new Error('A conexão mudou durante a atualização. Verifique as configurações antes de continuar.');
  }
  const membership=await ccFindMembership(client,userId);
  if(!membership||membership.couple_id!==coupleId)throw new Error('Não foi possível confirmar as configurações no servidor.');
  CC_CLOUD_STATE={...CC_CLOUD_STATE,...ccApplyMembershipState(membership)};
  if(!CC_CLOUD_STATE.libidoShareEnabled&&typeof ccSyncQueueState==='function'&&typeof S!=='undefined')ccSyncQueueState(S);
  return data;
}

async function ccConnectIdentity(){
  const flowId=++CC_CLOUD_FLOW_ID;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'connecting',error:''};
  try{
    const client=ccSupabase();
    let {data:{session},error}=await client.auth.getSession();
    if(error)throw error;
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    if(!session){
      const captchaToken=await ccTurnstileGetToken();
      if(flowId!==CC_CLOUD_FLOW_ID){ccTurnstileRemove();return CC_CLOUD_STATE;}
      ccTurnstileRemove();
      CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'connecting',error:''};
      if(typeof render==='function')render();
      const result=await client.auth.signInAnonymously({options:{captchaToken}});
      if(result.error)throw result.error;
      if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
      session=result.data.session;
    }
    if(!session||!session.user)throw new Error('A autenticação não retornou uma sessão válida.');
    const user=session.user;
    const membership=await ccFindMembership(client,user.id);
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    CC_CLOUD_STATE={
      phase:membership?'linked':'identity',
      userId:user.id,
      isAnonymous:!!user.is_anonymous,
      ...ccApplyMembershipState(membership),
      error:'',
      invite:null,
      requests:[],
      requestStatus:'',
      requestId:'',
      joinInput:CC_CLOUD_STATE.joinInput||'',
      cryptoKeyFingerprint:'',partnerCryptoFingerprint:'',cryptoKeyStatus:'',cryptoKeyBusy:false
    };
    if(membership)await ccLoadDeviceNames();
    if(membership&&typeof CCSecureSyncStateBootstrap!=='undefined'){
      try{
        const migration=await CCSecureSyncStateBootstrap.migrateLinked(user.id,membership.couple_id);
        CC_CLOUD_STATE={...CC_CLOUD_STATE,secureSyncStateMigration:migration};
      }catch(syncStateError){
        // A cópia antiga permanece intacta; não bloqueia a abertura do app,
        // mas impede qualquer futura sincronização segura até reconciliação.
        CC_CLOUD_STATE={...CC_CLOUD_STATE,syncError:'Não foi possível migrar o estado local da sincronização para o cofre protegido. Os dados antigos foram preservados.'};
      }
    }
    return CC_CLOUD_STATE;
  }catch(error){
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'error',error:error&&error.message?error.message:'Falha ao conectar com o Supabase.'};
    throw error;
  }
}

async function ccLinkGoogleIdentity(){
  const client=ccSupabase();
  const {data:{session},error}=await client.auth.getSession();
  if(error)throw error;
  if(!session||!session.user)throw new Error('Conecte este aparelho antes de vincular uma conta Google.');
  const user=session.user;
  if(user.is_anonymous!==true)throw new Error('Esta identidade já não é anônima. Não é necessário vinculá-la novamente.');
  if(CC_CLOUD_STATE.userId&&CC_CLOUD_STATE.userId!==user.id)throw new Error('A identidade ativa mudou. Atualize a conexão antes de continuar.');
  try{sessionStorage.setItem('cc-google-link-user-v1',user.id)}
  catch(error){throw new Error('O navegador não permitiu preparar a verificação segura do retorno. Nenhuma alteração foi feita.')}
  try{
    const result=await client.auth.linkIdentity({
      provider:'google',
      options:{redirectTo:'https://central-de-casal.pages.dev'+location.pathname+location.search}
    });
    if(result.error)throw result.error;
    return result;
  }catch(error){
    try{sessionStorage.removeItem('cc-google-link-user-v1')}catch(storageError){}
    throw error;
  }
}

async function ccRestoreIdentity(){
  const flowId=++CC_CLOUD_FLOW_ID;
  const joinInput=CC_CLOUD_STATE.joinInput||new URLSearchParams(location.search).get('convite')||'';
  try{
    const client=ccSupabase();
    const {data:{session},error}=await client.auth.getSession();
    if(error)throw error;
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    if(!session||!session.user){
      CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'idle',userId:'',isAnonymous:false,coupleId:'',memberRole:'',slot:null,personRole:null,libidoShareEnabled:false,joinInput,error:'',devices:[],deviceName:''};
      return CC_CLOUD_STATE;
    }
    let user=session.user;
    let googleLinkNotice='';
    let expectedGoogleLinkUser='';
    try{expectedGoogleLinkUser=sessionStorage.getItem('cc-google-link-user-v1')||''}catch(storageError){}
    if(expectedGoogleLinkUser){
      if(expectedGoogleLinkUser!==user.id){
        throw new Error('A identidade retornada pelo Google não corresponde à identidade original deste aparelho. A sessão foi preservada e nenhum espaço foi alterado.');
      }
      const {data:verifiedData,error:verifiedError}=await client.auth.getUser();
      if(verifiedError)throw verifiedError;
      const verifiedUser=verifiedData&&verifiedData.user;
      if(!verifiedUser||verifiedUser.id!==expectedGoogleLinkUser){
        throw new Error('Não foi possível confirmar a identidade original após o retorno do Google. A sessão foi preservada.');
      }
      user=verifiedUser;
      const identities=Array.isArray(verifiedUser.identities)?verifiedUser.identities:[];
      if(identities.some(identity=>identity.provider==='google')){
        try{sessionStorage.removeItem('cc-google-link-user-v1')}catch(storageError){}
      }else{
        googleLinkNotice='A conta Google não foi vinculada. A identidade original deste aparelho continua ativa; você pode tentar novamente.';
        try{sessionStorage.removeItem('cc-google-link-user-v1')}catch(storageError){}
      }
    }
    const membership=await ccFindMembership(client,user.id);
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    CC_CLOUD_STATE={
      ...CC_CLOUD_STATE,
      phase:membership?'linked':'identity',
      userId:user.id,
      isAnonymous:!!user.is_anonymous,
      coupleId:membership?membership.couple_id:'',
      memberRole:membership?membership.member_role:'',
      ...ccApplyMembershipState(membership),
      error:googleLinkNotice,
      joinInput
    };
    if(membership)await ccLoadDeviceNames();
    return CC_CLOUD_STATE;
  }catch(error){
    if(flowId!==CC_CLOUD_FLOW_ID)return CC_CLOUD_STATE;
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'error',error:error&&error.message?error.message:'Não foi possível recuperar a conexão salva.',joinInput};
    throw error;
  }
}

async function ccCreateCouple(){
  if(!CC_CLOUD_STATE.userId)throw new Error('Conecte a identidade deste aparelho primeiro.');
  if(CC_CLOUD_STATE.coupleId)return CC_CLOUD_STATE;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'creating',error:''};
  try{
    const client=ccSupabase();
    const {data,error}=await client.rpc('create_couple');
    if(error)throw error;
    if(!data)throw new Error('O servidor não retornou a identificação do espaço criado.');
    const membership=await ccFindMembership(client,CC_CLOUD_STATE.userId);
    if(!membership||membership.couple_id!==data)throw new Error('O espaço foi criado, mas não foi possível confirmar a associação. Não tente criar outro; atualize a verificação.');
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'linked',...ccApplyMembershipState(membership),error:''};
    return CC_CLOUD_STATE;
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'error',error:error&&error.message?error.message:'Não foi possível criar o espaço do casal.'};
    throw error;
  }
}

async function ccInviteAction(action,payload={}){
  const client=ccSupabase();
  const {data,error}=await client.functions.invoke('couple-invites',{body:{action,...payload}});
  let code=data&&data.error?data.error:'';
  if(error){
    if(!code&&error.context&&typeof error.context.clone==='function'){
      try{const detail=await error.context.clone().json();code=detail&&detail.error?detail.error:''}catch(parseError){}
    }
    if(!code)throw new Error(error.message||'Não foi possível concluir a operação de convite.');
  }
  if(code){
    const messages={
      unauthorized:'Sua sessão expirou. Conecte este aparelho novamente.',
      owner_membership_required:'Somente o responsável pelo espaço pode gerenciar convites.',
      invite_unavailable:'Este convite é inválido, expirou, foi cancelado ou já foi utilizado.',
      too_many_attempts:'Muitas tentativas. Aguarde 15 minutos antes de tentar novamente.',
      identity_already_linked:'Esta identidade já está vinculada a outro espaço.',
      identity_already_linked_or_request_processed:'Esta identidade já está vinculada ou este pedido já foi processado.',
      request_already_processed:'Este pedido já foi processado.',
      couple_full:'O espaço já possui duas pessoas vinculadas.',
      rate_limit_unavailable:'Não foi possível verificar o limite de tentativas. Tente novamente.',
      invite_creation_failed:'Não foi possível gerar o convite. Tente novamente.',
      request_not_created:'Não foi possível registrar o pedido. Verifique o convite e tente novamente.',
      last_member_cannot_leave:'O último participante não pode sair sozinho. Transfira o espaço antes.',
      not_linked:'Este aparelho não está vinculado a um espaço.'
    };
    throw new Error(messages[code]||'Não foi possível concluir a operação ('+code+').');
  }
  return data||{};
}

async function ccSaveDeviceName(name){
  const value=String(name||'').trim();
  if(!value||value.length>32||/[\u0000-\u001f\u007f]/.test(value))throw new Error('Use um nome de 1 a 32 caracteres.');
  await ccInviteAction('set_device_name',{name:value});
  CC_CLOUD_STATE={...CC_CLOUD_STATE,deviceName:value,error:''};
  await ccLoadDeviceNames();
  return CC_CLOUD_STATE;
}

async function ccLoadDeviceNames(){
  if(CC_CLOUD_STATE.phase!=='linked')return [];
  const userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  const result=await ccInviteAction('get_device_names');
  // Não aplique nomes retornados por uma sessão/vínculo que já mudou.
  if(CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.userId!==userId||CC_CLOUD_STATE.coupleId!==coupleId)return [];
  const devices=Array.isArray(result.devices)?result.devices:[];
  const own=devices.find(x=>x.is_current);
  CC_CLOUD_STATE={...CC_CLOUD_STATE,devices,deviceName:own?.name||''};
  return devices;
}
async function ccGenerateInvite(){
  if(CC_CLOUD_STATE.phase!=='linked'||CC_CLOUD_STATE.slot!==1)throw new Error('Somente o responsável pode gerar um convite.');
  const result=await ccInviteAction('create_invite');
  CC_CLOUD_STATE={...CC_CLOUD_STATE,invite:result,error:''};
  return result;
}

async function ccRequestJoin(value){
  if(!CC_CLOUD_STATE.userId)throw new Error('Conecte este aparelho primeiro.');
  if(CC_CLOUD_STATE.coupleId)throw new Error('Este aparelho já está vinculado a um espaço.');
  const raw=String(value||'').trim();
  if(!raw)throw new Error('Informe o código ou abra o link de convite.');
  let candidate=raw;
  try{
    const parsed=new URL(raw,location.href);
    candidate=parsed.searchParams.get('convite')||raw;
  }catch(error){}
  const result=/^\d{8}$/.test(candidate)
    ?await ccInviteAction('request_join',{code:candidate})
    :await ccInviteAction('request_join',{token:candidate});
  CC_CLOUD_STATE={...CC_CLOUD_STATE,requestStatus:result.status||'pending',requestId:result.request_id||CC_CLOUD_STATE.requestId,error:''};
  return result;
}

async function ccCheckInviteRequest(){
  if(!CC_CLOUD_STATE.requestId)throw new Error('Não há pedido de entrada para verificar neste aparelho.');
  const result=await ccInviteAction('check_request',{request_id:CC_CLOUD_STATE.requestId});
  if(result.status==='approved'){
    const membership=await ccFindMembership(ccSupabase(),CC_CLOUD_STATE.userId);
    if(!membership)throw new Error('O servidor aprovou o pedido, mas a associação ainda não apareceu. Tente verificar novamente.');
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'linked',...ccApplyMembershipState(membership),requestStatus:'approved',error:''};
  }else{
    CC_CLOUD_STATE={...CC_CLOUD_STATE,requestStatus:result.status||'pending',error:''};
  }
  return result;
}

async function ccRefreshInviteRequests(){
  const result=await ccInviteAction('list_requests');
  CC_CLOUD_STATE={...CC_CLOUD_STATE,requests:Array.isArray(result.requests)?result.requests:[],error:''};
  await ccLoadDeviceNames();
  return CC_CLOUD_STATE.requests;
}

async function ccReviewInviteRequest(requestId,approve){
  await ccInviteAction('review_request',{request_id:requestId,approve:!!approve});
  if(approve){
    const membership=await ccFindMembership(ccSupabase(),CC_CLOUD_STATE.userId);
    if(!membership){
      throw new Error('A aprovação foi registrada, mas não conseguimos confirmar o vínculo deste aparelho. Não crie outro espaço. Tente atualizar a verificação da conexão.');
    }
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'linked',...ccApplyMembershipState(membership),invite:null,error:''};
  }
  await ccRefreshInviteRequests();
  return CC_CLOUD_STATE;
}

async function ccCancelInvite(inviteId){
  await ccInviteAction('cancel_invite',{invite_id:inviteId});
  CC_CLOUD_STATE={...CC_CLOUD_STATE,invite:null,error:''};
  await ccRefreshInviteRequests();
  return CC_CLOUD_STATE;
}

async function ccLeaveCouple(){
  if(CC_CLOUD_STATE.phase!=='linked'||!CC_CLOUD_STATE.userId)throw new Error('Este aparelho não está vinculado a um espaço.');
  if(typeof CC_SYNC_RUNNING!=='undefined'&&CC_SYNC_RUNNING)throw new Error('Aguarde a sincronização terminar antes de desvincular este aparelho.');
  // Invalida qualquer restauração/conexão antiga ainda aguardando resposta.
  CC_CLOUD_FLOW_ID++;
  const importWasApproved=typeof ccSyncImportApproved==='function'&&ccSyncImportApproved();
  const syncSuspended=typeof ccSyncSuspendCurrentScope==='function'&&ccSyncSuspendCurrentScope();
  if(!syncSuspended)throw new Error('Não foi possível suspender a sincronização local. O aparelho não foi desvinculado; tente novamente.');
  try{
    await ccInviteAction('leave_couple');
  }catch(error){
    // Se a operação remota falhar, mantenha a autorização anterior. A validação
    // de membership continua protegendo qualquer tentativa de sincronização.
    if(importWasApproved&&typeof ccSyncWriteJson==='function'&&typeof ccSyncStorageKey==='function'&&typeof CC_SYNC_IMPORT_STORAGE!=='undefined'){
      const restored=ccSyncWriteJson(ccSyncStorageKey(CC_SYNC_IMPORT_STORAGE),{approved:true,restored_at:Date.now()});
      if(!restored)throw new Error('A desvinculação não foi confirmada e não foi possível restaurar a autorização local. As pendências foram preservadas; não autorize uma nova importação antes de verificar a conexão.');
    }
    throw error;
  }
  CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'identity',coupleId:'',memberRole:'',slot:null,personRole:null,libidoShareEnabled:false,invite:null,requests:[],requestStatus:'',requestId:'',error:''};
  return CC_CLOUD_STATE;
}

function ccCloudPanel(){
  const s=CC_CLOUD_STATE;
  const syncImport=typeof ccSyncImportStatus==='function'?ccSyncImportStatus():{approved:false,available:0,pending:0};
  const requests=Array.isArray(s.requests)?s.requests:[];
  const inviteIsActive=!!(s.invite&&new Date(s.invite.expires_at).getTime()>Date.now());
  const secondDeviceConnected=Array.isArray(s.devices)&&s.devices.some(device=>Number(device.slot)===2);
  let status='Ainda não conectado neste aparelho.';
  if(s.phase==='connecting')status='Conectando identidade…';
  else if(s.phase==='captcha')status='Confirme que você é uma pessoa para criar a identidade deste aparelho.';
  else if(s.phase==='creating')status='Criando o espaço compartilhado…';
  else if(s.phase==='identity')status='Identidade segura criada neste aparelho. Falta criar ou solicitar entrada em um espaço.';
  else if(s.phase==='linked')status='Espaço criado e identidade vinculada como '+(s.memberRole==='owner'?'responsável':'participante')+'.';
  else if(s.phase==='error')status='Não foi possível concluir a operação.';
  const inviteUrl=s.invite&&s.invite.token?location.origin+location.pathname+'?convite='+encodeURIComponent(s.invite.token):'';
  const incomingToken=new URLSearchParams(location.search).get('convite')||'';
  return `<section class="box" style="margin-top:24px"><h2>☁️ Conexão do casal</h2>
    <p style="margin:0 0 8px">${status}</p>
    ${s.userId?`<p class="mini" style="overflow-wrap:anywhere;margin:0 0 10px">Identidade deste aparelho: ${esc(s.userId)}</p>`:''}
    ${s.phase==='linked'?`<p class="mini">Identificador do espaço: ${esc(s.coupleId)}</p>`:''}
    ${s.error?`<p role="alert" style="color:var(--danger,#c44);margin:8px 0">${esc(s.error)}</p>`:''}
    ${(s.phase==='identity'||s.phase==='linked')&&s.isAnonymous?'<div style="margin:14px 0;padding:12px;border:1px solid var(--line,#ddd);border-radius:12px"><h3 style="margin:0 0 6px">🔐 Proteger o acesso a este aparelho</h3><p class="mini">Vincule esta identidade anônima à sua conta Google para facilitar a recuperação do acesso. Isso não altera o espaço do casal nem substitui a futura senha de criptografia.</p><button class="ghost" id="cc-link-google" style="width:100%">Vincular conta Google</button></div>':''}
    ${(s.phase==='identity'||s.phase==='linked')&&!s.isAnonymous?'<p class="mini" role="status">Conta Google vinculada a esta identidade.</p>':''}
    ${s.phase==='captcha'?'<div id="cc-turnstile" style="display:flex;justify-content:center;min-height:70px;margin:12px 0" aria-label="Verificação de segurança"></div><p class="mini" role="status">A verificação protege a criação de novas identidades. Ela não será solicitada novamente enquanto a sessão deste aparelho estiver salva.</p>':''}
    ${s.phase==='idle'||s.phase==='error'?`<button class="cta" id="cc-connect" style="width:100%">Conectar este aparelho</button>`:''}
    ${s.phase==='idle'||s.phase==='error'?'<label for="cc-invite-preview" style="margin-top:14px">Código ou link recebido (você pode preencher antes de conectar)</label><input id="cc-invite-preview" type="text" maxlength="512" value="'+esc(s.joinInput||incomingToken)+'" placeholder="Código de 8 dígitos ou link recebido">':''}
    ${s.phase==='identity'?`<button class="cta" id="cc-create" style="width:100%">Criar espaço do casal</button>
      <label for="cc-invite-input" style="margin-top:14px">Entrar em um espaço existente</label>
      <input id="cc-invite-input" type="text" autocomplete="off" maxlength="128" value="${esc(s.joinInput||incomingToken)}" placeholder="Código de 8 dígitos ou link/token do convite">
      <button class="ghost" id="cc-request-join" style="width:100%;margin-top:8px">Solicitar entrada</button>
      ${s.requestStatus==='pending'?`<p class="mini" role="status">Pedido enviado. Aguarde a aprovação de quem criou o convite.</p><button class="ghost" id="cc-check-request" style="width:100%;margin-top:6px">Verificar aprovação</button>`:''}
      ${s.requestStatus==='rejected'||s.requestStatus==='canceled'?`<p class="mini" role="status">O pedido foi ${s.requestStatus==='rejected'?'recusado':'cancelado'}. Você pode usar outro convite.</p>`:''}`:''}
    ${s.phase==='linked'&&s.slot===1?`<div style="margin-top:14px;border-top:1px solid var(--line,#ddd);padding-top:12px">
      <h3 style="margin:0 0 8px">Convidar a outra pessoa</h3>
      ${inviteIsActive?`<p class="mini">Convite válido até ${esc(new Date(s.invite.expires_at).toLocaleString())}.</p>
        <label for="cc-invite-code">Código de conexão</label>
        <input id="cc-invite-code" readonly value="${esc(s.invite.code)}" inputmode="numeric">
        <button class="ghost" id="cc-copy-code" style="width:100%;margin-top:6px">Copiar código</button>
        <div style="text-align:center;margin:14px 0">
          <canvas id="cc-invite-qr" aria-label="QR Code do convite"></canvas>
          <p class="mini" id="cc-qr-fallback">Preparando QR Code…</p>
        </div>
        <label for="cc-invite-link" style="margin-top:10px">Link de convite</label>
        <input id="cc-invite-link" readonly value="${esc(inviteUrl)}">
        <button class="ghost" id="cc-copy-link" style="width:100%;margin-top:6px">Copiar link</button>
        <button class="ghost" id="cc-cancel-invite" style="width:100%;margin-top:8px">Cancelar convite</button>`
        :` ${s.invite?`<p class="mini">O convite anterior expirou. Gere um novo para continuar.</p>`:''}<button class="cta" id="cc-create-invite" style="width:100%" ${secondDeviceConnected?'disabled aria-disabled="true" title="O outro aparelho já está conectado a este espaço."':''}>${secondDeviceConnected?'Outro aparelho já conectado':'Gerar convite temporário'}</button>`}
      <div style="display:flex;align-items:center;justify-content:space-between;gap:8px;margin-top:16px">
        <h3 style="margin:0">Pedidos de entrada</h3>
        <button class="ghost" id="cc-refresh-requests">Atualizar</button>
      </div>
      ${requests.length?requests.map(r=>`<div class="al"><p style="margin:0 0 6px"><b>Pedido recebido</b></p><small>${esc(new Date(r.requested_at).toLocaleString())} · Identidade: ${esc(r.requester_id.slice(0,8))}…</small><div class="row" style="margin-top:8px"><button class="cta" data-cc-approve="${esc(r.id)}">Aprovar</button><button class="ghost" data-cc-reject="${esc(r.id)}">Recusar</button></div></div>`).join(''):`<p class="mini">Nenhum pedido pendente no momento.</p>`}
    </div>`:''}

    ${s.phase==='linked'?`<div style="margin-top:16px;border-top:1px solid var(--line,#ddd);padding-top:12px">
      <h3 style="margin:0 0 8px">🔒 Compartilhamento de libido</h3>
      <p class="mini">A identificação é confirmada uma única vez neste aparelho. Cada participante decide separadamente se autoriza compartilhar seus próprios registros de libido.</p>
      ${s.personRole?`<p class="mini">Identificação confirmada no servidor: <b>${s.personRole==='ela'?'Ela':'Ele'}</b>.</p>${s.personRole===S.role?'':`<p role="alert" class="mini" style="color:var(--danger,#c44)">A identificação do servidor não corresponde ao perfil deste aparelho. O compartilhamento de libido está bloqueado.</p>`}`:`<p class="mini">Perfil configurado neste aparelho: <b>${S.role==='ela'?'Ela':S.role==='ele'?'Ele':'não definido'}</b>.</p><label style="display:flex;gap:10px;align-items:center;margin-top:10px"><input id="cc-confirm-person-role" type="checkbox" style="width:auto" ${S.role==='ela'||S.role==='ele'?'':'disabled'}> Confirmo que o perfil configurado neste aparelho é o exibido acima.</label>`}
      <label style="display:flex;gap:10px;align-items:center;margin-top:12px"><input id="cc-libido-share" type="checkbox" style="width:auto" ${s.libidoShareEnabled?'checked':''} ${s.personRole?(s.personRole===S.role?'':'disabled'):'disabled'}> Permitir compartilhar meus registros de libido</label>
      <button class="ghost" id="cc-save-libido-sharing" style="width:100%;margin-top:10px" ${s.syncing||(!s.personRole)||(s.personRole!==S.role)?'disabled':''}>${s.personRole?'Salvar consentimento':'Confirmar identificação e escolha'}</button>
      <p class="mini">O consentimento começa desativado. Ao desativá-lo, novos envios são bloqueados; registros já compartilhados permanecem no espaço e não são apagados automaticamente. A identificação confirmada não pode ser alterada nesta versão.</p>
    </div>`:''}
    ${s.phase==='linked'?'<div style="margin-top:16px;border-top:1px solid var(--line,#ddd);padding-top:12px"><h3 style="margin:0 0 8px">🔐 Identidade criptográfica do casal</h3><p class="mini">Esta etapa cadastra no servidor somente a chave pública deste aparelho. A chave privada permanece no cofre criptografado local. A sincronização de registros continua bloqueada até a troca e confirmação segura das chaves ser concluída.</p>'+(s.cryptoKeyFingerprint?'<p class="mini">Impressão digital deste aparelho</p><code style="display:block;overflow-wrap:anywhere;font-size:12px;padding:10px;border:1px solid var(--line,#ddd);border-radius:8px">'+esc(s.cryptoKeyFingerprint)+'</code><button class="ghost" id="cc-copy-own-crypto-fingerprint" style="width:100%;margin-top:6px">Copiar minha impressão digital</button>':'<p class="mini">A chave pública deste aparelho ainda não foi cadastrada.</p>')+(s.partnerCryptoFingerprint?'<p class="mini" style="margin-top:12px">Impressão digital recebida da outra pessoa</p><code style="display:block;overflow-wrap:anywhere;font-size:12px;padding:10px;border:1px solid var(--line,#ddd);border-radius:8px">'+esc(s.partnerCryptoFingerprint)+'</code><button class="ghost" id="cc-copy-partner-crypto-fingerprint" style="width:100%;margin-top:6px">Copiar impressão digital recebida</button>':'<p class="mini" style="margin-top:10px">A impressão digital da outra pessoa aparecerá aqui depois que ela cadastrar a própria chave pública.</p>')+(s.cryptoKeyStatus?'<p class="mini" role="status">'+esc(s.cryptoKeyStatus)+'</p>':'')+'<button class="cta" id="cc-register-crypto-key" style="width:100%;margin-top:10px" '+(s.cryptoKeyBusy?'disabled':'')+'>'+(s.cryptoKeyBusy?'Aguarde…':s.cryptoKeyFingerprint?'Verificar meu cadastro e consultar a outra pessoa':'Cadastrar chave pública deste aparelho')+'</button>'+(s.cryptoKeyFingerprint?'<button class="ghost" id="cc-refresh-partner-crypto" style="width:100%;margin-top:8px" '+(s.cryptoKeyBusy?'disabled':'')+'>Atualizar chave pública da outra pessoa</button>':'')+'<p class="mini" style="margin-top:10px">Importante: compare as impressões digitais completas pessoalmente ou por outro canal confiável. Não confirme uma chave apenas porque ela apareceu dentro deste aplicativo.</p></div>':''}
    ${s.phase==='linked'?'<div style="margin-top:16px;border-top:1px solid var(--line,#ddd);padding-top:12px"><h3 style="margin:0 0 8px">🔄 Sincronização dos registros</h3><p class="mini">Compartilha alertas, bem-estar, recados, ideias, humor, histórico do ciclo e libido quando a opção de compartilhamento estiver ativada. Registros privados e preferências deste aparelho permanecem locais.</p><p class="mini">Fila pendente neste espaço: <b>'+ccSyncQueueStatus().pending+'</b></p>'+(syncImport.approved?'<p class="mini">Importação deste aparelho autorizada para este espaço.</p>':'<div class="al" style="margin:10px 0"><b>Importação ainda não autorizada</b><p class="mini">Existem '+syncImport.available+' registros compartilháveis neste aparelho. Eles não serão enviados até você autorizar explicitamente a importação para este espaço.</p><button class="cta" id="cc-import-local" style="width:100%">Autorizar importação destes registros</button></div>')+(s.syncError?'<p role="alert" style="color:var(--danger,#c44)">'+esc(s.syncError)+'</p>':'')+(s.syncResult?'<p class="mini">Última sincronização: '+s.syncResult.pushed.sent+' enviados, '+s.syncResult.pulled.received+' recebidos, '+s.syncResult.pushed.conflicts+' conflitos e '+s.syncResult.pending+' pendentes.</p>':'')+(ccSyncConflicts().length?'<div class="al"><b>Alterações que precisam de decisão</b>'+ccSyncConflicts().map(([id,item])=>'<div style="border-top:1px solid var(--line,#ddd);padding-top:8px;margin-top:8px"><p class="mini">'+esc(item.record_type)+' · '+esc(item.reason)+'</p><div class="row"><button class="ghost" data-cc-conflict-local="'+esc(id)+'">Manter deste aparelho</button><button class="ghost" data-cc-conflict-remote="'+esc(id)+'" aria-disabled="'+(!item.remote?'true':'false')+'" title="'+(!item.remote?'Não há uma versão recebida disponível para este conflito.':'Aplicar a versão recebida')+'">Usar versão recebida</button></div></div>').join('')+'</div>':'')+'<button class="cta" id="cc-sync-now" style="width:100%" '+(s.syncing?'disabled':'')+'>'+(s.syncing?'Sincronizando…':'Sincronizar agora')+'</button></div>':''}
    ${s.phase==='linked'?'<div style="margin-top:16px;border-top:1px solid var(--line,#ddd);padding-top:12px"><h3 style="margin:0 0 8px">☁️ Backup criptografado do cofre</h3><p class="mini">Guarda no Supabase apenas o envelope da senha mestra e a identidade privada já criptografada pela chave deste cofre. A senha mestra e a chave em texto puro nunca são enviadas. O backup só acontece quando você tocar no botão.</p>'+(s.isAnonymous?'<p class="mini">Vincule uma conta Google para habilitar o backup recuperável.</p>':s.cryptoKeyFingerprint?'<button class="cta" id="cc-backup-secure-vault" style="width:100%" '+(s.cloudBackupBusy?'disabled':'')+'>'+(s.cloudBackupBusy?'Enviando envelope criptografado…':'Salvar backup criptografado na nuvem')+'</button>':'<p class="mini">Cadastre primeiro a chave pública deste aparelho.</p>')+(s.cloudBackupStatus?'<p class="mini" role="status">'+esc(s.cloudBackupStatus)+'</p>':'')+'<p class="mini">Para recuperar em outro aparelho, use “Restaurar backup criptografado da nuvem” na tela inicial de proteção. Será necessário entrar com a mesma conta Google e informar o código de recuperação.</p></div>':''}
${s.phase==='linked'?'<div style="margin-top:16px;border-top:1px solid var(--line,#ddd);padding-top:12px"><button class="ghost" id="cc-leave-couple" style="width:100%;color:var(--danger,#c44);border-color:var(--danger,#c44)">Desvincular este aparelho</button><p class="mini">Se o responsável sair, a outra pessoa assume a sala. Os registros e dados não serão apagados.</p></div>':''}
    ${s.phase==='connecting'||s.phase==='creating'?`<button class="ghost" disabled style="width:100%">Aguarde…</button>`:''}
    <p class="mini" style="margin:10px 0 0">A identidade é anônima e fica salva neste navegador/aparelho. Se os dados do navegador forem apagados ou o aparelho for perdido antes de configurar recuperação, essa identidade poderá ser perdida. Os registros compartilháveis só são enviados após o vínculo e a autorização de importação. Registros privados permanecem neste aparelho.</p>
    ${s.phase==='linked'?`<p class="mini" style="margin:8px 0 0">A sincronização acontece automaticamente enquanto o app estiver aberto, com verificações periódicas. Você também pode sincronizar manualmente a qualquer momento.</p>`:''}
  </section>`;
}
