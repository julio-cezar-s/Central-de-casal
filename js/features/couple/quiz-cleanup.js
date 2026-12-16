// Preferência individual de limpeza automática dos quizzes.
// A execução e a autorização ficam no banco; este arquivo só configura e exibe a regra.
let ccQuizCleanupState={
  loaded:false,loading:false,loadingFor:'',loadedFor:'',saving:false,error:'',
  enabled:false,interval_unit:'day',next_run_at:null,last_run_at:null
};

function ccQuizCleanupLinked(){
  return !!(typeof CC_CLOUD_STATE!=='undefined'&&CC_CLOUD_STATE.phase==='linked'&&CC_CLOUD_STATE.userId&&CC_CLOUD_STATE.coupleId);
}
function ccQuizCleanupKey(){return ccQuizCleanupLinked()?CC_CLOUD_STATE.userId+':'+CC_CLOUD_STATE.coupleId:'';}
function ccQuizCleanupFormatDate(value){
  if(!value)return '';
  const date=new Date(value);
  return Number.isNaN(date.getTime())?'':date.toLocaleString('pt-BR',{dateStyle:'short',timeStyle:'short'});
}
function ccQuizCleanupIntervalLabel(value){
  return ({hour:'a cada hora',day:'a cada dia',week:'a cada semana',month:'a cada mês'})[value]||'a cada dia';
}
async function ccQuizCleanupLoad(force){
  if(!ccQuizCleanupLinked())return;
  const key=ccQuizCleanupKey();
  if(ccQuizCleanupState.loading&&ccQuizCleanupState.loadingFor===key)return;
  if(ccQuizCleanupState.loaded&&ccQuizCleanupState.loadedFor===key&&!force)return;
  ccQuizCleanupState.loading=true;ccQuizCleanupState.loadingFor=key;ccQuizCleanupState.error='';
  try{
    const {data,error}=await ccSupabase().rpc('cc_get_quiz_cleanup_settings');
    if(error)throw error;
    const row=Array.isArray(data)?data[0]:data;
    if(ccQuizCleanupKey()!==key)return;
    ccQuizCleanupState={
      ...ccQuizCleanupState,loaded:true,loadedFor:key,
      enabled:!!(row&&row.enabled),
      interval_unit:row&&['hour','day','week','month'].includes(row.interval_unit)?row.interval_unit:'day',
      next_run_at:row&&row.next_run_at||null,
      last_run_at:row&&row.last_run_at||null,
      error:''
    };
  }catch(error){
    if(ccQuizCleanupKey()===key)ccQuizCleanupState.error=error&&error.message?error.message:'Não foi possível carregar a configuração.';
  }finally{
    if(ccQuizCleanupState.loadingFor===key){ccQuizCleanupState.loading=false;ccQuizCleanupState.loadingFor='';}
    if(typeof tab!=='undefined'&&tab==='cfg'&&typeof ccSettingsSection!=='undefined'&&ccSettingsSection==='quiz-cleanup')render();
  }
}
function vQuizCleanup(){
  if(!ccQuizCleanupLinked())return `<h2 style="margin-top:8px">🧹 Limpeza automática de quizzes</h2><p class="sub">Conecte este aparelho ao espaço do casal para configurar a limpeza automática.</p>`;
  const key=ccQuizCleanupKey();
  if((!ccQuizCleanupState.loaded||ccQuizCleanupState.loadedFor!==key)&&ccQuizCleanupState.loadingFor!==key)ccQuizCleanupLoad(false);
  if(ccQuizCleanupState.loadingFor===key||!ccQuizCleanupState.loaded||ccQuizCleanupState.loadedFor!==key)return `<h2 style="margin-top:8px">🧹 Limpeza automática de quizzes</h2><p class="sub">Carregando configuração segura do servidor…</p>`;
  const s=ccQuizCleanupState;
  return `<h2 style="margin-top:8px">🧹 Limpeza automática de quizzes</h2>
    <p class="sub" style="margin-top:0">Escolha quando o aplicativo deve apagar automaticamente todos os quizzes que você criou.</p>
    <label for="cc-quiz-cleanup-interval">Frequência da limpeza</label>
    <select id="cc-quiz-cleanup-interval" style="width:100%;margin-top:6px;padding:12px;border:1px solid var(--line);border-radius:10px;background:var(--card);color:var(--text)">
      <option value="hour" ${s.interval_unit==='hour'?'selected':''}>A cada hora</option>
      <option value="day" ${s.interval_unit==='day'?'selected':''}>A cada dia</option>
      <option value="week" ${s.interval_unit==='week'?'selected':''}>A cada semana</option>
      <option value="month" ${s.interval_unit==='month'?'selected':''}>A cada mês</option>
    </select>
    <label style="display:flex;align-items:center;gap:10px;margin-top:16px">
      <input type="checkbox" id="cc-quiz-cleanup-enabled" style="width:auto" ${s.enabled?'checked':''}>
      <span><b>Ativar limpeza automática</b></span>
    </label>
    <div class="quiz-privacy" style="margin-top:16px"><span>⚠️</span><div><b>O que será apagado</b><small>Em cada execução, todos os quizzes que você criou serão excluídos, inclusive os recém-criados. Os quizzes criados pelo outro participante não serão afetados. As respostas vinculadas também serão apagadas. Essa ação não pode ser desfeita.</small></div></div>
    <div style="margin-top:14px;padding:12px;border:1px solid var(--line);border-radius:12px">
      <p class="mini" style="margin:0 0 6px"><b>Status:</b> ${s.enabled?'Ativada':'Desativada'}</p>
      <p class="mini" style="margin:0 0 6px"><b>Frequência:</b> ${ccQuizCleanupIntervalLabel(s.interval_unit)}</p>
      <p class="mini" style="margin:0 0 6px"><b>Próxima limpeza:</b> ${s.enabled?ccQuizCleanupFormatDate(s.next_run_at)||'Aguardando agendamento':'—'}</p>
      <p class="mini" style="margin:0"><b>Última execução:</b> ${ccQuizCleanupFormatDate(s.last_run_at)||'Nenhuma'}</p>
    </div>
    ${s.error?`<p class="quiz-error" role="alert">${esc(s.error)}</p>`:''}
    <button class="cta" id="cc-quiz-cleanup-save" style="width:100%;margin-top:14px" ${s.saving?'disabled':''}>Salvar configuração</button>
    <p class="mini" style="margin:8px 0 0">A limpeza é executada no servidor, mesmo quando os celulares estiverem desligados. A verificação ocorre a cada minuto.</p>`;
}
function ccQuizCleanupConfirm(){
  return new Promise(resolve=>{
    const overlay=document.createElement('div');
    overlay.className='quiz-confirm-overlay';
    overlay.innerHTML=`<section class="quiz-confirm-dialog" role="dialog" aria-modal="true" aria-labelledby="quiz-cleanup-confirm-title" aria-describedby="quiz-cleanup-confirm-description">
      <div class="quiz-confirm-icon" aria-hidden="true">⚠️</div>
      <h2 id="quiz-cleanup-confirm-title">Ativar exclusão automática?</h2>
      <p id="quiz-cleanup-confirm-description">Todos os quizzes que você criou serão apagados no intervalo escolhido, inclusive os novos. As respostas também serão apagadas. Os quizzes do outro participante serão preservados.</p>
      <div class="quiz-confirm-actions">
        <button type="button" class="ghost" data-quiz-cleanup-cancel>Cancelar</button>
        <button type="button" class="quiz-confirm-delete" data-quiz-cleanup-confirm>Ativar limpeza</button>
      </div>
    </section>`;
    const finish=value=>{document.removeEventListener('keydown',onKey);overlay.remove();resolve(value)};
    const onKey=event=>{if(event.key==='Escape')finish(false)};
    overlay.addEventListener('click',event=>{if(event.target===overlay)finish(false)});
    overlay.querySelector('[data-quiz-cleanup-cancel]').addEventListener('click',()=>finish(false));
    overlay.querySelector('[data-quiz-cleanup-confirm]').addEventListener('click',()=>finish(true));
    document.addEventListener('keydown',onKey);
    document.body.appendChild(overlay);
    overlay.querySelector('[data-quiz-cleanup-cancel]').focus();
  });
}
async function ccQuizCleanupSave(){
  if(!ccQuizCleanupLinked())return toast('Conecte este aparelho ao espaço do casal primeiro.');
  const enabled=!!document.getElementById('cc-quiz-cleanup-enabled')?.checked;
  const interval=document.getElementById('cc-quiz-cleanup-interval')?.value||'day';
  if(!['hour','day','week','month'].includes(interval))return toast('Escolha uma frequência válida.');
  if(enabled===ccQuizCleanupState.enabled&&interval===ccQuizCleanupState.interval_unit){toast('A configuração já está atualizada.');return;}
  if(enabled&&(!ccQuizCleanupState.enabled||interval!==ccQuizCleanupState.interval_unit)){
    if(!await ccQuizCleanupConfirm())return;
  }
  const button=document.getElementById('cc-quiz-cleanup-save');
  if(button){button.disabled=true;button.textContent='Salvando…'}
  try{
    const {data,error}=await ccSupabase().rpc('cc_set_quiz_cleanup_settings',{
      p_enabled:enabled,p_interval_unit:interval
    });
    if(error)throw error;
    const row=Array.isArray(data)?data[0]:data;
    if(!row)throw new Error('O servidor não confirmou a configuração.');
    ccQuizCleanupState={
      ...ccQuizCleanupState,loaded:true,enabled:!!row.enabled,
      interval_unit:row.interval_unit,next_run_at:row.next_run_at||null,
      last_run_at:row.last_run_at||null,error:''
    };
    toast(enabled?'Limpeza automática programada.':'Limpeza automática desativada.');
    render();
  }catch(error){
    ccQuizCleanupState.error=error&&error.message?error.message:'Não foi possível salvar a configuração.';
    render();
  }
}
function bindQuizCleanupSettings(){
  const button=document.getElementById('cc-quiz-cleanup-save');
  if(button)button.onclick=ccQuizCleanupSave;
}
