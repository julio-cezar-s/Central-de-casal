// Quiz privado entre os dois participantes. Respostas fora de S e da sincronização geral.
let ccQuizRows=[],ccQuizAnswerRows=[],ccQuizCouple='',ccQuizLoadedCouple='',ccQuizLoading=false;
let ccQuizError='',ccQuizChannel=null,ccQuizRealtimeStatus='DISCONNECTED',ccQuizRenderPending=false,ccQuizReloadPending=false,ccQuizReloadRenderPending=false,ccQuizLastTab='';
let ccQuizView='list',ccQuizOpenId='',ccQuizTitleDraft='',ccQuizQuestionsDraft='',ccQuizAnswerDraft={};

function ccQuizIsLinked(){
  return !!(CC_CLOUD_STATE&&CC_CLOUD_STATE.phase==='linked'&&CC_CLOUD_STATE.userId&&CC_CLOUD_STATE.coupleId&&typeof S!=='undefined'&&S.setup&&S.role);
}
function ccQuizStopRealtime(){
  if(ccQuizChannel&&CC_SUPABASE_CLIENT){
    try{CC_SUPABASE_CLIENT.removeChannel(ccQuizChannel)}catch(error){}
  }
  ccQuizChannel=null;ccQuizCouple='';ccQuizRealtimeStatus='DISCONNECTED';
}
function ccQuizHasEditor(){
  const active=document.activeElement,root=document.getElementById('app');
  return !!(active&&root&&root.contains(active)&&active.matches('input,textarea,select,[contenteditable="true"]'));
}
async function ccQuizLoad(renderAfter){
  if(!ccQuizIsLinked())return;
  if(ccQuizLoading){ccQuizReloadPending=true;ccQuizReloadRenderPending=ccQuizReloadRenderPending||!!renderAfter;return}
  const userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  ccQuizLoading=true;ccQuizError='';
  try{
    const client=ccSupabase();
    const [quizzes,answers]=await Promise.all([
      client.from('couple_quizzes')
        .select('id,couple_id,created_by,recipient_id,title,questions,created_at,answers_shared_at')
        .eq('couple_id',coupleId).order('created_at',{ascending:false}),
      client.from('couple_quiz_answers')
        .select('quiz_id,couple_id,responder_id,answers,shared_at,submitted_at,updated_at')
        .eq('couple_id',coupleId)
    ]);
    if(quizzes.error)throw quizzes.error;
    if(answers.error)throw answers.error;
    if(!ccQuizIsLinked()||CC_CLOUD_STATE.userId!==userId||CC_CLOUD_STATE.coupleId!==coupleId)return;
    ccQuizRows=Array.isArray(quizzes.data)?quizzes.data:[];
    ccQuizAnswerRows=Array.isArray(answers.data)?answers.data:[];
    ccQuizLoadedCouple=coupleId;
  }catch(error){
    ccQuizError=error&&error.message?error.message:'Não foi possível carregar os quizzes.';
  }finally{
    ccQuizLoading=false;
    if(renderAfter&&typeof render==='function'&&tab==='quiz'){if(ccQuizHasEditor())ccQuizRenderPending=true;else{ccQuizRenderPending=false;render()}}
    if(ccQuizReloadPending){const shouldRender=ccQuizReloadRenderPending;ccQuizReloadPending=false;ccQuizReloadRenderPending=false;ccQuizLoad(shouldRender)}
  }
}
function ccQuizEnsureRealtime(){
  if(!ccQuizIsLinked()){
    if(ccQuizChannel)ccQuizStopRealtime();
    ccQuizRows=[];ccQuizAnswerRows=[];ccQuizLoadedCouple='';ccQuizLastTab='';
    return;
  }
  const enteredQuiz=tab==='quiz'&&ccQuizLastTab!=='quiz';
  ccQuizLastTab=tab;
  const coupleId=CC_CLOUD_STATE.coupleId;
  if(ccQuizChannel&&ccQuizCouple===coupleId){
    if(tab==='quiz'&&(enteredQuiz||ccQuizLoadedCouple!==coupleId)&&!ccQuizLoading)ccQuizLoad(true);
    return;
  }
  ccQuizStopRealtime();
  ccQuizCouple=coupleId;
  const client=ccSupabase();
  ccQuizChannel=client.channel('couple-quiz-'+coupleId)
    .on('postgres_changes',{event:'*',schema:'public',table:'couple_quizzes',filter:'couple_id=eq.'+coupleId},()=>ccQuizLoad(true))
    .on('postgres_changes',{event:'*',schema:'public',table:'couple_quiz_answers',filter:'couple_id=eq.'+coupleId},()=>ccQuizLoad(true))
    .subscribe(status=>{
      ccQuizRealtimeStatus=status;
      if(status==='SUBSCRIBED'&&tab==='quiz')ccQuizLoad(true);
    });
  if(tab==='quiz'&&ccQuizLoadedCouple!==coupleId&&!ccQuizLoading)ccQuizLoad(true);
}
function ccQuizAnswerFor(quizId){
  return ccQuizAnswerRows.find(item=>item.quiz_id===quizId)||null;
}
function ccQuizDate(value){
  const date=new Date(value);
  return Number.isNaN(date.getTime())?'':date.toLocaleDateString('pt-BR');
}
function ccQuizBack(){
  ccQuizView='list';ccQuizOpenId='';ccQuizAnswerDraft={};
  render();scrollTo(0,0);
}
function ccQuizOpen(id){
  const quiz=ccQuizRows.find(item=>item.id===id);
  if(!quiz)return;
  ccQuizOpenId=id;ccQuizView='detail';
  const answer=ccQuizAnswerFor(id);
  ccQuizAnswerDraft=answer&&answer.answers?{...answer.answers}:{};
  render();scrollTo(0,0);
}
function vQuiz(){
  ccQuizEnsureRealtime();
  if(!ccQuizIsLinked()){
    return `<div class="hd"><div><h1>Quiz um para o outro</h1><p class="sub">Perguntas especiais para vocês se conhecerem ainda mais.</p></div></div>
      <section class="box quiz-empty"><div class="quiz-lock">🔒</div><h2>Espaço privado do casal</h2><p>Conecte os dois aparelhos em <b>Opções → Conexão e sincronização</b> para criar e responder quizzes.</p><button class="cta" id="quiz-open-connection">Abrir conexão</button></section>`;
  }
  if(ccQuizLoading&&ccQuizLoadedCouple!==CC_CLOUD_STATE.coupleId){
    return `<div class="hd"><div><h1>Quiz um para o outro</h1><p class="sub">Carregando seu espaço privado…</p></div></div><div class="empty">🔒 Conectando ao espaço do casal…</div>`;
  }
  if(ccQuizView==='create')return vQuizCreate();
  if(ccQuizView==='detail')return vQuizDetail();
  const userId=CC_CLOUD_STATE.userId;
  const cards=ccQuizRows.map(quiz=>{
    const mine=quiz.created_by===userId,answer=ccQuizAnswerFor(quiz.id);
    const status=mine?(quiz.answers_shared_at?'Respostas compartilhadas':'Respostas privadas'):(answer?'Você já respondeu':'Aguardando sua resposta');
    return `<article class="quiz-card"><div class="quiz-card-top"><span class="quiz-icon">❓</span><span class="quiz-status">${mine?'Enviado':'Recebido'}</span></div><h3>${esc(quiz.title)}</h3><p>${quiz.questions.length} perguntas · ${ccQuizDate(quiz.created_at)}</p><div class="quiz-card-bottom"><span>${esc(status)}</span><button class="ghost" data-quiz-open="${esc(quiz.id)}">Abrir ›</button></div></article>`;
  }).join('');
  return `<div class="hd"><div><h1>Quiz um para o outro</h1><p class="sub">Uma forma leve e privada de descobrir o que o outro pensa.</p></div></div>
    <section class="quiz-privacy"><span>🔒</span><div><b>Suas respostas são privadas</b><small>Só quem respondeu pode vê-las. O compartilhamento é opcional e manual.</small></div></section>
    <button class="cta quiz-create-button" id="quiz-new">＋ Criar um quiz</button>
    <div class="quiz-live"><span class="${ccQuizRealtimeStatus==='SUBSCRIBED'?'quiz-live-dot':'quiz-live-dot off'}"></span>${ccQuizRealtimeStatus==='SUBSCRIBED'?'Atualização instantânea ativa':'Conectando atualização instantânea…'}</div>
    ${ccQuizError?`<p class="quiz-error" role="alert">${esc(ccQuizError)} <button class="ghost" id="quiz-retry">Tentar novamente</button></p>`:''}
    <h2 class="quiz-section-title">Seus quizzes</h2>
    ${cards||'<div class="empty">Nenhum quiz ainda. Crie o primeiro e envie para a outra pessoa. 💙</div>'}`;
}
function vQuizCreate(){
  return `<div class="hd"><div><h1>Novo quiz</h1><p class="sub">Prepare perguntas para a outra pessoa responder.</p></div><button class="ghost" id="quiz-back">‹ Voltar</button></div>
    <section class="box quiz-form"><label for="quiz-title">Título do quiz</label><input id="quiz-title" maxlength="80" value="${esc(ccQuizTitleDraft)}" placeholder="Ex.: O quanto você me conhece?">
    <label for="quiz-questions">Perguntas</label><textarea id="quiz-questions" rows="8" maxlength="5000" placeholder="Qual é minha lembrança favorita com você?&#10;Qual lugar eu gostaria de conhecer?&#10;O que sempre melhora meu dia?">${esc(ccQuizQuestionsDraft)}</textarea>
    <p class="mini">Escreva uma pergunta por linha. De 1 a 15 perguntas, com até 300 caracteres cada.</p>
    <p class="mini">O quiz será enviado somente ao outro participante. As respostas dele não serão mostradas a você sem autorização.</p>
    <button class="cta" id="quiz-create-save" style="width:100%">Enviar quiz 💌</button></section>`;
}
function vQuizDetail(){
  const quiz=ccQuizRows.find(item=>item.id===ccQuizOpenId);
  if(!quiz){ccQuizView='list';return vQuiz()}
  const userId=CC_CLOUD_STATE.userId,mine=quiz.created_by===userId,answer=ccQuizAnswerFor(quiz.id);
  if(mine){
    return `<div class="hd"><div><h1>${esc(quiz.title)}</h1><p class="sub">${quiz.questions.length} perguntas · Enviado em ${ccQuizDate(quiz.created_at)}</p></div><button class="ghost" id="quiz-back">‹ Voltar</button></div>
      <section class="quiz-privacy"><span>🔒</span><div><b>${quiz.answers_shared_at?'Respostas compartilhadas':'Respostas privadas'}</b><small>${quiz.answers_shared_at?'A outra pessoa escolheu compartilhar as respostas com você.':'Somente quem respondeu pode consultar as respostas. O criador não tem acesso enquanto elas permanecerem privadas.'}</small></div></section>
      ${quiz.answers_shared_at&&answer?quiz.questions.map((question,index)=>`<article class="quiz-question"><small>Pergunta ${index+1}</small><b>${esc(question.text)}</b><p class="quiz-shared-answer">${esc(answer.answers[question.id]||'')}</p></article>`).join(''):'<div class="empty">As respostas ainda não foram compartilhadas. A decisão de compartilhar pertence exclusivamente a quem respondeu. 💙</div>'}`;
  }
  const fields=quiz.questions.map((question,index)=>{
    const value=ccQuizAnswerDraft[question.id]||'';
    return `<div class="quiz-question"><label for="quiz-answer-${esc(question.id)}"><small>Pergunta ${index+1}</small><b>${esc(question.text)}</b></label><textarea id="quiz-answer-${esc(question.id)}" data-quiz-answer="${esc(question.id)}" rows="3" maxlength="2000" placeholder="Sua resposta…">${esc(value)}</textarea></div>`;
  }).join('');
  return `<div class="hd"><div><h1>${esc(quiz.title)}</h1><p class="sub">${quiz.questions.length} perguntas para responder com calma.</p></div><button class="ghost" id="quiz-back">‹ Voltar</button></div>
    <section class="quiz-privacy"><span>🔒</span><div><b>Resposta privada por padrão</b><small>O criador do quiz não consegue ler suas respostas até você tocar em compartilhar.</small></div></section>
    ${fields}
    <button class="cta" id="quiz-answer-save" style="width:100%">Salvar minhas respostas</button>
    ${answer?`<button class="ghost" id="quiz-share" style="width:100%;margin-top:8px">${quiz.answers_shared_at?'Tornar minhas respostas privadas novamente':'Compartilhar respostas com quem criou o quiz'}</button>`:''}
    ${quiz.answers_shared_at?'<p class="mini">Suas respostas estão compartilhadas. Você pode torná-las privadas novamente a qualquer momento.</p>':''}`;
}
async function ccQuizCreate(){
  if(!ccQuizIsLinked())throw new Error('Conecte os dois aparelhos antes de criar um quiz.');
  const title=(document.getElementById('quiz-title')?.value||'').trim();
  const lines=(document.getElementById('quiz-questions')?.value||'').split(/\r?\n/).map(value=>value.trim()).filter(Boolean);
  if(!title)throw new Error('Informe um título para o quiz.');
  if(!lines.length||lines.length>15)throw new Error('Escreva de 1 a 15 perguntas, uma por linha.');
  if(lines.some(value=>value.length>300))throw new Error('Cada pergunta pode ter no máximo 300 caracteres.');
  const client=ccSupabase(),userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  const {data:partner,error:partnerError}=await client.from('couple_members')
    .select('user_id').eq('couple_id',coupleId).is('revoked_at',null)
    .neq('user_id',userId).limit(1).maybeSingle();
  if(partnerError)throw partnerError;
  if(!partner||!partner.user_id)throw new Error('O outro aparelho ainda não está vinculado a este espaço.');
  const questions=lines.map(text=>({id:ccQuizUuid(),text}));
  const {error}=await client.from('couple_quizzes').insert({
    couple_id:coupleId,created_by:userId,recipient_id:partner.user_id,title,questions
  });
  if(error)throw error;
  ccQuizTitleDraft='';ccQuizQuestionsDraft='';ccQuizView='list';
  await ccQuizLoad(false);render();toast('Quiz enviado! 💌');
}
function ccQuizUuid(){
  if(typeof ccSyncUuid==='function')return ccSyncUuid();
  if(window.crypto&&typeof window.crypto.randomUUID==='function')return window.crypto.randomUUID();
  throw new Error('Este aparelho não oferece geração segura de identificadores.');
}
async function ccQuizSaveAnswers(){
  const quiz=ccQuizRows.find(item=>item.id===ccQuizOpenId);
  if(!quiz||quiz.recipient_id!==CC_CLOUD_STATE.userId)throw new Error('Este quiz não está destinado a este aparelho.');
  const answers={};
  for(const question of quiz.questions){
    const value=String(ccQuizAnswerDraft[question.id]||'').trim();
    if(!value)throw new Error('Responda todas as perguntas antes de salvar.');
    if(value.length>2000)throw new Error('Cada resposta pode ter no máximo 2000 caracteres.');
    answers[question.id]=value;
  }
  const client=ccSupabase(),existing=ccQuizAnswerFor(quiz.id);
  const result=existing
    ?await client.from('couple_quiz_answers').update({answers}).eq('quiz_id',quiz.id).eq('responder_id',CC_CLOUD_STATE.userId)
    :await client.from('couple_quiz_answers').insert({quiz_id:quiz.id,couple_id:quiz.couple_id,responder_id:CC_CLOUD_STATE.userId,answers,shared_at:null});
  if(result.error)throw result.error;
  await ccQuizLoad(false);render();toast('Suas respostas foram salvas em privado. 🔒');
}
async function ccQuizToggleShare(){
  const answer=ccQuizAnswerFor(ccQuizOpenId);
  const quiz=ccQuizRows.find(item=>item.id===ccQuizOpenId);
  if(!answer||answer.responder_id!==CC_CLOUD_STATE.userId||!quiz)throw new Error('Salve suas respostas antes de compartilhar.');
  const sharing=!quiz.answers_shared_at;
  if(sharing&&!confirm('Compartilhar suas respostas com a pessoa que criou este quiz? Você poderá torná-las privadas novamente depois.'))return;
  const client=ccSupabase(),timestamp=sharing?new Date().toISOString():null;
  if(sharing){
    const answerUpdate=await client.from('couple_quiz_answers')
      .update({shared_at:timestamp}).eq('quiz_id',ccQuizOpenId).eq('responder_id',CC_CLOUD_STATE.userId);
    if(answerUpdate.error)throw answerUpdate.error;
    const visibilityUpdate=await client.from('couple_quizzes')
      .update({answers_shared_at:timestamp}).eq('id',ccQuizOpenId).eq('recipient_id',CC_CLOUD_STATE.userId);
    if(visibilityUpdate.error)throw visibilityUpdate.error;
  }else{
    const visibilityUpdate=await client.from('couple_quizzes')
      .update({answers_shared_at:null}).eq('id',ccQuizOpenId).eq('recipient_id',CC_CLOUD_STATE.userId);
    if(visibilityUpdate.error)throw visibilityUpdate.error;
    const answerUpdate=await client.from('couple_quiz_answers')
      .update({shared_at:null}).eq('quiz_id',ccQuizOpenId).eq('responder_id',CC_CLOUD_STATE.userId);
    if(answerUpdate.error)throw answerUpdate.error;
  }
  await ccQuizLoad(false);render();
  toast(sharing?'Respostas compartilhadas 💙':'Respostas privadas novamente 🔒');
}
function bindQuiz(){
  const q=selector=>document.querySelector(selector);
  if(q('#quiz-open-connection'))q('#quiz-open-connection').onclick=()=>{if(typeof ccSettingsSection!=='undefined')ccSettingsSection='connection';tab='cfg';render();scrollTo(0,0)};
  if(q('#quiz-new'))q('#quiz-new').onclick=()=>{ccQuizTitleDraft='';ccQuizQuestionsDraft='';ccQuizView='create';render()};
  if(q('#quiz-back'))q('#quiz-back').onclick=ccQuizBack;
  if(q('#quiz-title'))q('#quiz-title').oninput=e=>{ccQuizTitleDraft=e.target.value};
  if(q('#quiz-questions'))q('#quiz-questions').oninput=e=>{ccQuizQuestionsDraft=e.target.value};
  if(q('#quiz-create-save'))q('#quiz-create-save').onclick=async()=>{try{q('#quiz-create-save').disabled=true;await ccQuizCreate()}catch(error){toast(error.message||'Não foi possível enviar o quiz.');if(q('#quiz-create-save'))q('#quiz-create-save').disabled=false}};
  document.querySelectorAll('[data-quiz-open]').forEach(button=>button.onclick=()=>ccQuizOpen(button.dataset.quizOpen));
  document.querySelectorAll('[data-quiz-answer]').forEach(field=>field.oninput=e=>{ccQuizAnswerDraft[field.dataset.quizAnswer]=e.target.value});
  if(q('#quiz-answer-save'))q('#quiz-answer-save').onclick=async()=>{try{q('#quiz-answer-save').disabled=true;await ccQuizSaveAnswers()}catch(error){toast(error.message||'Não foi possível salvar as respostas.');if(q('#quiz-answer-save'))q('#quiz-answer-save').disabled=false}};
  if(q('#quiz-share'))q('#quiz-share').onclick=async()=>{try{await ccQuizToggleShare()}catch(error){toast(error.message||'Não foi possível alterar o compartilhamento.')}};
  if(q('#quiz-retry'))q('#quiz-retry').onclick=()=>ccQuizLoad(true);
}

if(!window.__ccQuizFocusBound){document.addEventListener('focusout',()=>{if(!ccQuizRenderPending)return;setTimeout(()=>{if(ccQuizRenderPending&&!ccQuizHasEditor()&&tab==='quiz'){ccQuizRenderPending=false;render()}},120)});window.__ccQuizFocusBound=true}
