const CC_SUPABASE_URL="https://ffnyzxehgqbmwcxmsydu.supabase.co";
const CC_SUPABASE_KEY="sb_publishable_B-5DFiz9dZOwf7s9JVnLjg_wzyRg88Q";
let CC_SUPABASE_CLIENT=null;
let CC_CLOUD_STATE={phase:'idle',userId:'',isAnonymous:false,coupleId:'',memberRole:'',slot:null,error:''};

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
  return CC_SUPABASE_CLIENT;
}

async function ccFindMembership(client,userId){
  const {data,error}=await client
    .from('couple_members')
    .select('couple_id,member_role,slot')
    .eq('user_id',userId)
    .is('revoked_at',null)
    .limit(1);
  if(error)throw error;
  return data&&data.length?data[0]:null;
}

async function ccConnectIdentity(){
  CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'connecting',error:''};
  try{
    const client=ccSupabase();
    let {data:{session},error}=await client.auth.getSession();
    if(error)throw error;
    if(!session){
      const result=await client.auth.signInAnonymously();
      if(result.error)throw result.error;
      session=result.data.session;
    }
    if(!session||!session.user)throw new Error('A autenticação não retornou uma sessão válida.');
    const user=session.user;
    const membership=await ccFindMembership(client,user.id);
    CC_CLOUD_STATE={
      phase:membership?'linked':'identity',
      userId:user.id,
      isAnonymous:!!user.is_anonymous,
      coupleId:membership?membership.couple_id:'',
      memberRole:membership?membership.member_role:'',
      slot:membership?membership.slot:null,
      error:''
    };
    return CC_CLOUD_STATE;
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'error',error:error&&error.message?error.message:'Falha ao conectar com o Supabase.'};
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
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'linked',coupleId:membership.couple_id,memberRole:membership.member_role,slot:membership.slot,error:''};
    return CC_CLOUD_STATE;
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,phase:'error',error:error&&error.message?error.message:'Não foi possível criar o espaço do casal.'};
    throw error;
  }
}

function ccCloudPanel(){
  const s=CC_CLOUD_STATE;
  let status='Ainda não conectado neste aparelho.';
  if(s.phase==='connecting')status='Conectando identidade…';
  else if(s.phase==='creating')status='Criando o espaço compartilhado…';
  else if(s.phase==='identity')status='Identidade segura criada neste aparelho. Falta criar o espaço do casal.';
  else if(s.phase==='linked')status='Espaço criado e identidade vinculada como '+(s.memberRole==='owner'?'responsável':'participante')+'.';
  else if(s.phase==='error')status='Não foi possível concluir a operação.';
  return `<section class="box" style="margin-top:24px"><h2>☁️ Conexão do casal</h2>
    <p style="margin:0 0 8px">${status}</p>
    ${s.userId?`<p class="mini" style="overflow-wrap:anywhere;margin:0 0 10px">Identidade deste aparelho: ${esc(s.userId)}</p>`:''}
    ${s.phase==='linked'?`<p class="mini">Identificador do espaço: ${esc(s.coupleId)}</p>`:''}
    ${s.error?`<p role="alert" style="color:var(--danger,#c44);margin:8px 0">${esc(s.error)}</p>`:''}
    ${s.phase==='idle'||s.phase==='error'?`<button class="cta" id="cc-connect" style="width:100%">Conectar este aparelho</button>`:''}
    ${s.phase==='identity'?`<button class="cta" id="cc-create" style="width:100%">Criar espaço do casal</button>`:''}
    ${s.phase==='connecting'||s.phase==='creating'?`<button class="ghost" disabled style="width:100%">Aguarde…</button>`:''}
    <p class="mini" style="margin:10px 0 0">A identidade é anônima e fica salva neste navegador/aparelho. Se os dados do navegador forem apagados ou o aparelho for perdido antes de configurar recuperação, essa identidade poderá ser perdida. Nenhum registro pessoal foi enviado ao banco nesta etapa.</p>
    ${s.phase==='linked'?`<p class="mini" style="margin:8px 0 0">O espaço já existe, mas a sincronização dos registros ainda não foi ativada.</p>`:''}
  </section>`;
}
