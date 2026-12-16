// Quiz privado entre os dois participantes. Respostas fora de S e da sincronização geral.
let ccQuizRows=[],ccQuizAnswerRows=[],ccQuizCouple='',ccQuizLoadedCouple='',ccQuizLoading=false;
let ccQuizError='',ccQuizChannel=null,ccQuizRealtimeStatus='DISCONNECTED',ccQuizRenderPending=false,ccQuizReloadPending=false,ccQuizReloadRenderPending=false,ccQuizLastTab='';
let ccQuizView='list',ccQuizOpenId='',ccQuizTitleDraft='',ccQuizQuestionsDraft='',ccQuizAnswerDraft={};
let ccQuizSaveFeedbackTimer=null;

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

const CC_QUIZ_PACKS=[
 {id:'memorias',title:'Memórias do casal',icon:'📸',description:'Momentos, histórias e lembranças de vocês.',questions:[
  {text:'Qual momento nosso eu gostaria de reviver?',type:'text'},
  {text:'Qual programa combina mais com uma lembrança especial nossa?',type:'choice',options:['Uma viagem','Um jantar especial','Um dia simples juntos','Uma aventura inesperada']},
  {text:'Quanto nossas pequenas lembranças do dia a dia são importantes para mim?',type:'scale'},
  {text:'Qual lugar representa uma memória marcante para nós?',type:'text'},
  {text:'Qual dessas lembranças eu contaria primeiro para alguém?',type:'choice',options:['Nosso primeiro encontro','Uma viagem ou passeio','Uma conquista juntos','Uma situação engraçada']}
 ]},
 {id:'preferencias',title:'Gostos e preferências',icon:'💛',description:'Descubram o quanto conhecem os gostos um do outro.',questions:[
  {text:'Qual seria meu encontro perfeito?',type:'choice',options:['Cinema e lanche','Jantar tranquilo','Passeio ao ar livre','Ficar em casa juntos']},
  {text:'Que tipo de viagem eu escolheria agora?',type:'choice',options:['Praia','Montanha e natureza','Cidade movimentada','Lugar tranquilo e isolado']},
  {text:'Quanto eu gosto de experimentar comidas novas?',type:'scale'},
  {text:'Qual música, filme ou série eu gostaria de compartilhar com você?',type:'text'},
  {text:'O que mais costuma melhorar meu humor?',type:'choice',options:['Carinho e atenção','Conversar e rir','Descansar um pouco','Comer algo que gosto']}
 ]},
 {id:'rotina',title:'Nosso dia a dia',icon:'☀️',description:'Hábitos, convivência e detalhes da rotina.',questions:[
  {text:'Qual hábito meu você percebe primeiro durante a semana?',type:'text'},
  {text:'Como eu prefiro descansar depois de um dia cansativo?',type:'choice',options:['Conversando com você','Assistindo algo','Ficando em silêncio','Saindo para fazer algo']},
  {text:'Quanto eu valorizo receber mensagens durante o dia?',type:'scale'},
  {text:'Qual tarefa cotidiana eu menos gosto de fazer?',type:'text'},
  {text:'Em um dia livre, o que eu escolheria?',type:'choice',options:['Dormir e relaxar','Passear juntos','Encontrar amigos ou família','Fazer algo diferente']}
 ]},
 {id:'diversao',title:'Diversão e personalidade',icon:'🎲',description:'Respostas leves para rir e se surpreender.',questions:[
  {text:'Se ganhássemos um fim de semana livre, o que eu escolheria?',type:'choice',options:['Uma viagem','Um passeio diferente','Maratona de filmes e séries','Um dia sem planos']},
  {text:'Qual característica minha aparece mais em jogos e brincadeiras?',type:'choice',options:['Competitivo(a)','Criativo(a)','Engraçado(a)','Observador(a)']},
  {text:'Quanto eu gosto de surpresas?',type:'scale'},
  {text:'Qual desafio divertido eu toparia fazer com você?',type:'text'},
  {text:'Se pudéssemos aprender algo juntos, o que eu escolheria?',type:'choice',options:['Dançar','Cozinhar','Um esporte','Um idioma ou habilidade nova']}
 ]},
 {id:'carinho',title:'Carinho e conexão',icon:'💞',description:'Afeto, cuidado e formas de demonstrar amor.',questions:[
  {text:'Qual gesto simples me faz sentir cuidado(a)?',type:'text'},
  {text:'Como eu mais gosto de receber carinho?',type:'choice',options:['Abraços e contato','Palavras carinhosas','Ajuda e atitudes','Tempo de qualidade']},
  {text:'Quanto eu sinto que conseguimos conversar abertamente?',type:'scale'},
  {text:'O que você faz que costuma me deixar feliz?',type:'text'},
  {text:'Quando preciso de apoio, o que mais espero de você?',type:'choice',options:['Que me escute','Que me abrace','Que me ajude a encontrar soluções','Que respeite meu tempo']}
 ]}
];
function vQuizPacks(){
 return `<div class="hd"><div><h1>Quizzes prontos</h1><p class="sub">Escolha um tema e envie perguntas preparadas para vocês.</p></div><button class="ghost" id="quiz-back">‹ Voltar</button></div>
 <section class="quiz-privacy"><span>🔒</span><div><b>Privacidade preservada</b><small>Quem responder mantém as respostas privadas até decidir compartilhá-las.</small></div></section>
 <div class="quiz-pack-grid">${CC_QUIZ_PACKS.map(pack=>`<button class="quiz-pack-card" data-quiz-pack="${pack.id}"><span>${pack.icon}</span><b>${esc(pack.title)}</b><small>${esc(pack.description)}</small><em>5 perguntas · Escolher ›</em></button>`).join('')}</div>`;
}
async function ccQuizStartPack(packId){
 const pack=CC_QUIZ_PACKS.find(item=>item.id===packId);
 if(!pack)throw new Error('Este conjunto de perguntas não foi encontrado.');
 if(!ccQuizIsLinked())throw new Error('Conecte os dois aparelhos antes de enviar um quiz.');
 const client=ccSupabase(),userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
 const {data:partner,error:partnerError}=await client.from('couple_members')
  .select('user_id').eq('couple_id',coupleId).is('revoked_at',null)
  .neq('user_id',userId).limit(1).maybeSingle();
 if(partnerError)throw partnerError;
 if(!partner||!partner.user_id)throw new Error('O outro aparelho ainda não está vinculado a este espaço.');
 const questions=pack.questions.map((question,index)=>({id:ccQuizUuid(),text:question.text,type:question.type,options:question.options||[],order:index+1}));
 const {error}=await client.from('couple_quizzes').insert({couple_id:coupleId,created_by:userId,recipient_id:partner.user_id,title:pack.title,questions});
 if(error)throw error;
 ccQuizView='list';await ccQuizLoad(false);render();toast('Quiz pronto enviado! 💌');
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
  if(ccQuizView==='packs')return vQuizPacks();
  if(ccQuizView==='detail')return vQuizDetail();
  const userId=CC_CLOUD_STATE.userId;
  const cards=ccQuizRows.map(quiz=>{
    const mine=quiz.created_by===userId,answer=ccQuizAnswerFor(quiz.id);
    const status=mine?(quiz.answers_shared_at?'Respostas compartilhadas':'Respostas privadas'):(answer?'Você já respondeu':'Aguardando sua resposta');
    return `<article class="quiz-card"><div class="quiz-card-top"><span class="quiz-icon">❓</span><span class="quiz-status">${mine?'Enviado':'Recebido'}</span></div><h3>${esc(quiz.title)}</h3><p>${quiz.questions.length} perguntas · ${ccQuizDate(quiz.created_at)}</p><div class="quiz-card-bottom"><span>${esc(status)}</span><div class="quiz-card-actions"><button class="ghost" data-quiz-open="${esc(quiz.id)}">Abrir ›</button>${mine?`<button class="quiz-delete" data-quiz-delete="${esc(quiz.id)}" aria-label="Excluir quiz">Excluir</button>`:''}</div></div></article>`;
  }).join('');
  return `<div class="hd"><div><h1>Quiz um para o outro</h1><p class="sub">Uma forma leve e privada de descobrir o que o outro pensa.</p></div></div>
    <section class="quiz-privacy"><span>🔒</span><div><b>Suas respostas são privadas</b><small>Só quem respondeu pode vê-las. O compartilhamento é opcional e manual.</small></div></section>
    <div class="quiz-mode-actions"><button class="cta quiz-create-button" id="quiz-new">＋ Escrever minhas perguntas</button><button class="ghost quiz-packs-button" id="quiz-packs">✨ Escolher perguntas prontas</button></div>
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
    let control='';
    if(question.type==='choice'&&Array.isArray(question.options)&&question.options.length){
      control=`<div class="quiz-choice-list">${question.options.map(option=>`<label class="quiz-choice"><input type="radio" name="quiz-answer-${esc(question.id)}" data-quiz-answer="${esc(question.id)}" value="${esc(option)}" ${value===option?'checked':''}><span>${esc(option)}</span></label>`).join('')}</div>`;
    }else if(question.type==='scale'){
      control=`<div class="quiz-scale"><select id="quiz-answer-${esc(question.id)}" data-quiz-answer="${esc(question.id)}"><option value="">Escolha de 1 a 5</option>${[1,2,3,4,5].map(n=>`<option value="${n}" ${String(value)===String(n)?'selected':''}>${n} ${['','Muito pouco','Pouco','Mais ou menos','Bastante','Muito'][n]}</option>`).join('')}</select></div>`;
    }else{
      control=`<textarea id="quiz-answer-${esc(question.id)}" data-quiz-answer="${esc(question.id)}" rows="3" maxlength="2000" placeholder="Sua resposta…">${esc(value)}</textarea>`;
    }
    return `<div class="quiz-question"><div><small>Pergunta ${index+1}</small><b>${esc(question.text)}</b></div>${control}</div>`;
  }).join('');
  return `<div class="hd"><div><h1>${esc(quiz.title)}</h1><p class="sub">${quiz.questions.length} perguntas para responder com calma.</p></div><button class="ghost" id="quiz-back">‹ Voltar</button></div>
    <section class="quiz-privacy"><span>🔒</span><div><b>Resposta privada por padrão</b><small>O criador do quiz não consegue ler suas respostas até você tocar em compartilhar.</small></div></section>
    ${fields}
    <button class="cta" id="quiz-answer-save" style="width:100%">Salvar minhas respostas</button>
    ${answer?`<button class="ghost" id="quiz-share" style="width:100%;margin-top:8px">${quiz.answers_shared_at?'Tornar minhas respostas privadas novamente':'Compartilhar respostas com quem criou o quiz'}</button>`:''}
    ${quiz.answers_shared_at?'<p class="mini">Suas respostas estão compartilhadas. Você pode torná-las privadas novamente a qualquer momento.</p>':''}`;
}
function ccQuizConfirmDelete(){
  return new Promise(resolve=>{
    const overlay=document.createElement('div');
    overlay.className='quiz-confirm-overlay';
    overlay.innerHTML=`<section class="quiz-confirm-dialog" role="dialog" aria-modal="true" aria-labelledby="quiz-confirm-title" aria-describedby="quiz-confirm-description">
      <div class="quiz-confirm-icon" aria-hidden="true">🗑️</div>
      <h2 id="quiz-confirm-title">Excluir este quiz?</h2>
      <p id="quiz-confirm-description">As respostas vinculadas também serão apagadas. Essa ação não pode ser desfeita.</p>
      <div class="quiz-slide-confirm">
        <div class="quiz-slide-track" data-slide-track>
          <div class="quiz-slide-fill" data-slide-fill></div>
          <span class="quiz-slide-label" data-slide-label>Deslize para excluir</span>
          <button type="button" class="quiz-slide-thumb" data-slide-thumb role="slider" tabindex="0" aria-label="Deslizar para excluir o quiz" aria-valuemin="0" aria-valuemax="100" aria-valuenow="0">›</button>
        </div>
        <small class="quiz-slide-hint" data-slide-hint>Arraste o botão até o final para confirmar</small>
      </div>
      <div class="quiz-confirm-actions">
        <button type="button" class="ghost" data-quiz-cancel>Cancelar</button>
      </div>
    </section>`;
    const thumb=overlay.querySelector('[data-slide-thumb]');
    const track=overlay.querySelector('[data-slide-track]');
    const fill=overlay.querySelector('[data-slide-fill]');
    const label=overlay.querySelector('[data-slide-label]');
    const hint=overlay.querySelector('[data-slide-hint]');
    let progress=0,dragging=false,pointerId=null,settled=false;
    const finish=value=>{
      if(settled)return;
      settled=true;
      document.removeEventListener('keydown',onKey);
      overlay.remove();
      resolve(value);
    };
    const update=value=>{
      progress=Math.max(0,Math.min(100,value));
      const travel=Math.max(0,track.clientWidth-thumb.offsetWidth-10);
      const distance=travel*progress/100;
      thumb.style.left=(5+distance)+'px';
      fill.style.width=distance+'px';
      thumb.setAttribute('aria-valuenow',String(Math.round(progress)));
      thumb.setAttribute('aria-valuetext',progress>=100?'Pronto para confirmar':'Arraste até o final');
      if(progress>=100){label.textContent='Solte para excluir';hint.textContent='A exclusão será executada ao soltar';}
      else{label.textContent='Deslize para excluir';hint.textContent='Arraste o botão até o final para confirmar';}
    };
    const reset=()=>{
      dragging=false;pointerId=null;update(0);
      hint.textContent='Não chegou ao final. Tente novamente ou cancele.';
    };
    const onKey=event=>{
      if(event.key==='Escape'){finish(false);return;}
      if(event.target!==thumb)return;
      if(['ArrowRight','ArrowUp'].includes(event.key)){event.preventDefault();update(progress+10)}
      else if(['ArrowLeft','ArrowDown'].includes(event.key)){event.preventDefault();update(progress-10)}
      else if(event.key==='Home'){event.preventDefault();update(0)}
      else if(['Enter',' '].includes(event.key)&&progress>=100){event.preventDefault();finish(true)}
    };
    thumb.addEventListener('pointerdown',event=>{
      if(settled)return;
      event.preventDefault();dragging=true;pointerId=event.pointerId;
      thumb.setPointerCapture(pointerId);
    });
    thumb.addEventListener('pointermove',event=>{
      if(!dragging||event.pointerId!==pointerId)return;
      const rect=track.getBoundingClientRect();
      const knob=thumb.getBoundingClientRect().width;
      const start=rect.left+track.clientLeft+5+knob/2;
      const available=Math.max(1,track.clientWidth-knob-10);
      update(((event.clientX-start)/available)*100);
    });
    const release=event=>{
      if(!dragging||event.pointerId!==pointerId)return;
      dragging=false;pointerId=null;
      if(progress>=98){update(100);finish(true)}else reset();
    };
    thumb.addEventListener('pointerup',release);
    thumb.addEventListener('pointercancel',reset);
    overlay.addEventListener('click',event=>{if(event.target===overlay)finish(false)});
    overlay.querySelector('[data-quiz-cancel]').addEventListener('click',()=>finish(false));
    document.addEventListener('keydown',onKey);
    document.body.appendChild(overlay);
    thumb.focus();
  });
}
async function ccQuizDelete(quizId){
  const quiz=ccQuizRows.find(item=>item.id===quizId);
  if(!quiz||quiz.created_by!==CC_CLOUD_STATE.userId)throw new Error('Você só pode excluir os quizzes que criou.');
  if(!await ccQuizConfirmDelete())return;
  const client=ccSupabase();
  const {error}=await client.from('couple_quizzes').delete().eq('id',quizId).eq('created_by',CC_CLOUD_STATE.userId);
  if(error)throw error;
  ccQuizRows=ccQuizRows.filter(item=>item.id!==quizId);
  ccQuizAnswerRows=ccQuizAnswerRows.filter(item=>item.quiz_id!==quizId);
  if(ccQuizOpenId===quizId){ccQuizOpenId='';ccQuizView='list'}
  await ccQuizLoad(false);
  render();
  toast('Quiz excluído. 🗑️');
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
    if(question.type==='choice'&&(!Array.isArray(question.options)||!question.options.includes(value)))throw new Error('Selecione uma das opções em cada pergunta.');
    if(question.type==='scale'&&!['1','2','3','4','5'].includes(value))throw new Error('Escolha uma nota de 1 a 5 em cada pergunta.');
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
  if(q('#quiz-packs'))q('#quiz-packs').onclick=()=>{ccQuizView='packs';render();scrollTo(0,0)};
  document.querySelectorAll('[data-quiz-pack]').forEach(button=>button.onclick=async()=>{try{button.disabled=true;await ccQuizStartPack(button.dataset.quizPack)}catch(error){toast(error.message||'Não foi possível enviar o quiz pronto.');button.disabled=false}});
  if(q('#quiz-back'))q('#quiz-back').onclick=ccQuizBack;
  if(q('#quiz-title'))q('#quiz-title').oninput=e=>{ccQuizTitleDraft=e.target.value};
  if(q('#quiz-questions'))q('#quiz-questions').oninput=e=>{ccQuizQuestionsDraft=e.target.value};
  if(q('#quiz-create-save'))q('#quiz-create-save').onclick=async()=>{try{q('#quiz-create-save').disabled=true;await ccQuizCreate()}catch(error){toast(error.message||'Não foi possível enviar o quiz.');if(q('#quiz-create-save'))q('#quiz-create-save').disabled=false}};
  document.querySelectorAll('[data-quiz-open]').forEach(button=>button.onclick=()=>ccQuizOpen(button.dataset.quizOpen));
  document.querySelectorAll('[data-quiz-delete]').forEach(button=>button.onclick=async()=>{try{button.disabled=true;await ccQuizDelete(button.dataset.quizDelete)}catch(error){toast(error.message||'Não foi possível excluir o quiz.');button.disabled=false}});
  document.querySelectorAll('[data-quiz-answer]').forEach(field=>field.oninput=e=>{ccQuizAnswerDraft[field.dataset.quizAnswer]=e.target.value});
  if(q('#quiz-answer-save'))q('#quiz-answer-save').onclick=async()=>{
    const button=q('#quiz-answer-save');
    if(!button||button.disabled)return;
    button.disabled=true;
    button.classList.add('quiz-save-loading');
    button.textContent='Salvando...';
    button.setAttribute('aria-live','polite');
    try{
      await ccQuizSaveAnswers();
      const successButton=q('#quiz-answer-save');
      if(!successButton)return;
      successButton.disabled=true;
      successButton.classList.remove('quiz-save-loading');
      successButton.classList.add('quiz-save-success');
      successButton.textContent='✓ Respostas salvas!';
      if(ccQuizSaveFeedbackTimer)clearTimeout(ccQuizSaveFeedbackTimer);
      ccQuizSaveFeedbackTimer=setTimeout(()=>{
        const current=q('#quiz-answer-save');
        if(current){
          current.textContent='Salvar minhas respostas';
          current.classList.remove('quiz-save-success','quiz-save-loading');
          current.disabled=false;
        }
        ccQuizSaveFeedbackTimer=null;
      },1400);
    }catch(error){
      const current=q('#quiz-answer-save');
      if(current){
        current.disabled=false;
        current.classList.remove('quiz-save-loading','quiz-save-success','quiz-save-error');
        current.textContent='Salvar minhas respostas';
        void current.offsetWidth;
        current.classList.add('quiz-save-error');
        setTimeout(()=>current.classList.remove('quiz-save-error'),450);
      }
      toast(error.message||'Não foi possível salvar as respostas.');
    }
  };
  if(q('#quiz-share'))q('#quiz-share').onclick=async()=>{try{await ccQuizToggleShare()}catch(error){toast(error.message||'Não foi possível alterar o compartilhamento.')}};
  if(q('#quiz-retry'))q('#quiz-retry').onclick=()=>ccQuizLoad(true);
}

if(!window.__ccQuizFocusBound){document.addEventListener('focusout',()=>{if(!ccQuizRenderPending)return;setTimeout(()=>{if(ccQuizRenderPending&&!ccQuizHasEditor()&&tab==='quiz'){ccQuizRenderPending=false;render()}},120)});window.__ccQuizFocusBound=true}
