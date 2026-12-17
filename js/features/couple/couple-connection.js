function bindCoupleConnection(){
const q=s=>document.querySelector(s);
document.querySelectorAll('[data-cc-conflict-local]').forEach(button=>button.onclick=()=>{
  try{ccSyncResolveConflict(button.dataset.ccConflictLocal,'local');render();toast('Versão deste aparelho mantida. Toque em sincronizar novamente para enviá-la.')}
  catch(error){toast(error&&error.message?error.message:'Não foi possível resolver o conflito.')}
});
document.querySelectorAll('[data-cc-conflict-remote]').forEach(button=>button.onclick=()=>{
  if(button.getAttribute('aria-disabled')==='true'){
    toast('Não há uma versão recebida disponível para este conflito.');
    return;
  }
  try{ccSyncResolveConflict(button.dataset.ccConflictRemote,'remote');render();toast('Versão recebida aplicada neste aparelho.')}
  catch(error){toast(error&&error.message?error.message:'Não foi possível resolver o conflito.')}
});
if(q('#cc-import-local'))q('#cc-import-local').onclick=async()=>{
  const button=q('#cc-import-local');
  if(button)button.disabled=true;
  try{
    const result=await ccSyncApproveImport();
    render();
    toast('Importação autorizada. '+result.pending+' registros preparados para sincronização.');
  }catch(error){
    if(button)button.disabled=false;
    toast(error&&error.message?error.message:'Não foi possível autorizar a importação.');
  }
};
if(q('#cc-sync-now'))q('#cc-sync-now').onclick=async()=>{
  if(CC_CLOUD_STATE.syncing)return;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,syncing:true,syncError:''};
  render();
  try{
    const result=await ccSyncRun();
    if(result.skipped){CC_CLOUD_STATE={...CC_CLOUD_STATE,syncing:false};render();toast('Já existe uma sincronização em andamento.');return}
    CC_CLOUD_STATE={...CC_CLOUD_STATE,syncing:false,syncError:'',syncResult:result};
    render();
    const total=result.pushed.sent+result.pulled.received;
    toast('Sincronização concluída. '+total+' registros enviados ou recebidos; '+result.pending+' pendentes.');
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,syncing:false,syncError:error&&error.message?error.message:'Falha ao sincronizar.'};
    render();
    toast('Não foi possível sincronizar. Confira o aviso na tela.');
  }
};
const ccConfirmRole=q('#cc-confirm-person-role');
if(ccConfirmRole)ccConfirmRole.onchange=()=>{
  const checkbox=q('#cc-libido-share'),saveButton=q('#cc-save-libido-sharing');
  if(checkbox)checkbox.disabled=!ccConfirmRole.checked;
  if(saveButton)saveButton.disabled=!ccConfirmRole.checked||!!CC_CLOUD_STATE.syncing;
};
const ccSaveSharing=q('#cc-save-libido-sharing');
if(ccSaveSharing)ccSaveSharing.onclick=async()=>{
  const confirmed=!!(ccConfirmRole&&ccConfirmRole.checked);
  const personRole=CC_CLOUD_STATE.personRole||(confirmed&&['ela','ele'].includes(S.role)?S.role:'');
  const checkbox=q('#cc-libido-share');
  if(!personRole){toast('Confirme o perfil configurado neste aparelho antes de continuar.');return}
  ccSaveSharing.disabled=true;
  try{
    const enabled=!!(checkbox&&checkbox.checked);
    await ccSaveMySharingSettings(personRole,enabled);
    render();
    toast(enabled?'Identificação confirmada e consentimento ativado.':'Configuração salva. Novos envios de libido estão desativados; registros já compartilhados foram mantidos.');
  }catch(error){
    ccSaveSharing.disabled=false;
    toast(error&&error.message?error.message:'Não foi possível salvar o consentimento no servidor.');
  }
};
const ccJoinPreview=q('#cc-invite-preview');
if(ccJoinPreview)ccJoinPreview.oninput=e=>{CC_CLOUD_STATE={...CC_CLOUD_STATE,joinInput:e.target.value};};
const ccQr=q('#cc-invite-qr');
if(ccQr){
  const fallback=q('#cc-qr-fallback');
  const link=CC_CLOUD_STATE.invite
    ?location.origin+location.pathname+'?convite='+encodeURIComponent(CC_CLOUD_STATE.invite.token)
    :'';
  if(window.QRCode&&typeof window.QRCode.toCanvas==='function'){
    window.QRCode.toCanvas(ccQr,link,{width:220,margin:2,errorCorrectionLevel:'M'},error=>{
      if(fallback)fallback.textContent=error?'QR Code indisponível. Use o código ou link abaixo.':'A outra pessoa pode escanear este QR Code.';
    });
  }else if(fallback){
    fallback.textContent='QR Code indisponível no momento. Use o código ou link abaixo.';
  }
}
if(q('#cc-link-google'))q('#cc-link-google').onclick=async()=>{
  const button=q('#cc-link-google');
  button.disabled=true;
  button.textContent='Preparando vinculação…';
  try{
    await ccLinkGoogleIdentity();
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,error:error&&error.message?error.message:'Não foi possível iniciar a vinculação Google.'};
    render();
    toast(CC_CLOUD_STATE.error);
  }
};
if(q('#cc-connect'))q('#cc-connect').onclick=async()=>{
  const task=ccConnectIdentity();
  render();
  try{
    await task;
    render();
    toast(CC_CLOUD_STATE.coupleId?'Identidade conectada ao espaço existente.':'Identidade criada. Agora crie o espaço do casal.');
  }catch(error){
    render();
    toast('Falha na conexão. Confira a mensagem exibida.');
  }
};
if(q('#cc-create'))q('#cc-create').onclick=async()=>{
  const task=ccCreateCouple();
  render();
  try{
    await task;
    render();
    toast('Espaço do casal criado com segurança.');
  }catch(error){
    render();
    toast('Não foi possível criar o espaço. Confira a mensagem exibida.');
  }
};
const ccRun=async(task,message)=>{
  render();
  try{await task;render();toast(message)}
  catch(error){CC_CLOUD_STATE={...CC_CLOUD_STATE,error:error&&error.message?error.message:'Falha na operação.'};render();toast(CC_CLOUD_STATE.error)}
};
if(q('#cc-create-invite'))q('#cc-create-invite').onclick=()=>ccRun(ccGenerateInvite(),'Convite criado. Compartilhe o código ou link.');
if(q('#cc-request-join'))q('#cc-request-join').onclick=()=>{
  const value=q('#cc-invite-input')?.value||'';
  return ccRun(ccRequestJoin(value),'Pedido enviado. Aguarde a aprovação.');
};
if(q('#cc-check-request'))q('#cc-check-request').onclick=()=>ccRun(ccCheckInviteRequest(),'Status do pedido atualizado.');
if(q('#cc-refresh-requests'))q('#cc-refresh-requests').onclick=()=>ccRun(ccRefreshInviteRequests(),'Pedidos atualizados.');
if(q('#cc-cancel-invite'))q('#cc-cancel-invite').onclick=()=>{
  if(!confirm('Cancelar este convite? Ele não poderá mais ser utilizado.'))return;
  return ccRun(ccCancelInvite(CC_CLOUD_STATE.invite?.invite_id),'Convite cancelado.');
};
if(q('#cc-save-device-name'))q('#cc-save-device-name').onclick=()=>ccRun(ccSaveDeviceName(q('#cc-device-name')?.value||''),'Nome do aparelho salvo e compartilhado.');
if(q('#cc-refresh-device-names'))q('#cc-refresh-device-names').onclick=()=>ccRun(ccLoadDeviceNames(),'Nomes dos aparelhos atualizados.');
if(q('#cc-leave-couple'))q('#cc-leave-couple').onclick=()=>{
  const owner=CC_CLOUD_STATE.slot===1;
  const message=owner
    ?'Desvincular este aparelho? A outra pessoa assumirá a sala como responsável. Os dados e registros serão mantidos.'
    :'Desvincular este aparelho? O responsável continuará com a sala. Os dados e registros serão mantidos.';
  if(!confirm(message))return;
  return ccRun(ccLeaveCouple(),'Aparelho desvinculado. Você já pode entrar em outra sala ou criar um novo espaço.');
};
const ccRegisterCrypto=q('#cc-register-crypto-key');
if(ccRegisterCrypto)ccRegisterCrypto.onclick=async()=>{
  if(CC_CLOUD_STATE.cryptoKeyBusy)return;
  const userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:true,cryptoKeyStatus:'Cadastrando somente a chave pública…'};
  render();
  try{
    const registered=await CCSecureIdentity.registerCurrentDevice(ccSupabase(),coupleId,userId);
    let partnerFingerprint='',partnerStatus='A outra pessoa ainda não cadastrou a chave pública.';
    try{
      const partner=await CCSecureIdentity.getPartnerPublicKey(ccSupabase(),coupleId,userId);
      partnerFingerprint=partner.fingerprint;
      partnerStatus='Chave pública da outra pessoa recebida. Compare a impressão digital por um canal independente antes de qualquer troca de chave.';
    }catch(error){partnerStatus=error&&error.message?error.message:partnerStatus;}
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:false,cryptoKeyFingerprint:registered.fingerprint,partnerCryptoFingerprint:partnerFingerprint,cryptoKeyStatus:partnerStatus};
    render();
    toast(registered.alreadyRegistered?'A chave pública deste aparelho já estava cadastrada.':'Chave pública cadastrada. A chave privada permaneceu protegida neste aparelho.');
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:false,cryptoKeyStatus:error&&error.message?error.message:'Não foi possível cadastrar a chave pública.'};
    render();
    toast(CC_CLOUD_STATE.cryptoKeyStatus);
  }
};
const ccBackupVault=q('#cc-backup-secure-vault');
if(ccBackupVault)ccBackupVault.onclick=async()=>{
  if(CC_CLOUD_STATE.cloudBackupBusy)return;
  const userId=CC_CLOUD_STATE.userId,coupleId=CC_CLOUD_STATE.coupleId;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,cloudBackupBusy:true,cloudBackupStatus:'Preparando o backup criptografado…'};
  render();
  try{
    const result=await CCSecureCloudVault.publish(ccSupabase(),coupleId,userId);
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cloudBackupBusy:false,cloudBackupStatus:result.created?'Backup criptografado criado no Supabase.':'Envelope do cofre atualizado; a identidade privada remota foi preservada.'};
    render();
    toast('Backup criptografado salvo. Nenhuma senha em texto puro foi enviada.');
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cloudBackupBusy:false,cloudBackupStatus:error&&error.message?error.message:'Não foi possível salvar o backup criptografado.'};
    render();
    toast(CC_CLOUD_STATE.cloudBackupStatus);
  }
};
const ccRefreshPartner=q('#cc-refresh-partner-crypto');
if(ccRefreshPartner)ccRefreshPartner.onclick=async()=>{
  if(CC_CLOUD_STATE.cryptoKeyBusy)return;
  CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:true,cryptoKeyStatus:'Consultando a chave pública da outra pessoa…'};
  render();
  try{
    const partner=await CCSecureIdentity.getPartnerPublicKey(ccSupabase(),CC_CLOUD_STATE.coupleId,CC_CLOUD_STATE.userId);
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:false,partnerCryptoFingerprint:partner.fingerprint,cryptoKeyStatus:'Chave pública recebida. Compare a impressão digital por um canal independente.'};
    render();
    toast('Impressão digital atualizada.');
  }catch(error){
    CC_CLOUD_STATE={...CC_CLOUD_STATE,cryptoKeyBusy:false,cryptoKeyStatus:error&&error.message?error.message:'A outra pessoa ainda não cadastrou a chave pública.'};
    render();
    toast(CC_CLOUD_STATE.cryptoKeyStatus);
  }
};
const ccCopyFeedbackTimers=new Map();
const ccCopyWithFeedback=async(button,value,originalLabel,errorMessage)=>{
  if(!button||button.disabled)return;
  button.disabled=true;
  try{
    await navigator.clipboard.writeText(value);
    const previous=ccCopyFeedbackTimers.get(button);
    if(previous)clearTimeout(previous);
    button.textContent='✓ Copiado!';
    button.classList.add('copy-success');
    const timer=setTimeout(()=>{
      button.textContent=originalLabel;
      button.classList.remove('copy-success');
      button.disabled=false;
      ccCopyFeedbackTimers.delete(button);
    },1100);
    ccCopyFeedbackTimers.set(button,timer);
    toast(originalLabel==='Copiar código'?'Código copiado.':'Link copiado.');
  }catch(error){
    button.disabled=false;
    button.textContent=originalLabel;
    button.classList.remove('copy-success');
    toast(errorMessage);
  }
};
if(q('#cc-copy-own-crypto-fingerprint'))q('#cc-copy-own-crypto-fingerprint').onclick=()=>{
  ccCopyWithFeedback(q('#cc-copy-own-crypto-fingerprint'),CC_CLOUD_STATE.cryptoKeyFingerprint||'','Copiar minha impressão digital','Não foi possível copiar a impressão digital.');
};
if(q('#cc-copy-partner-crypto-fingerprint'))q('#cc-copy-partner-crypto-fingerprint').onclick=()=>{
  ccCopyWithFeedback(q('#cc-copy-partner-crypto-fingerprint'),CC_CLOUD_STATE.partnerCryptoFingerprint||'','Copiar impressão digital recebida','Não foi possível copiar a impressão digital.');
};
if(q('#cc-copy-code'))q('#cc-copy-code').onclick=()=>{
  ccCopyWithFeedback(q('#cc-copy-code'),CC_CLOUD_STATE.invite?.code||'','Copiar código','Não foi possível copiar automaticamente. Selecione e copie o código.');
};
if(q('#cc-copy-link'))q('#cc-copy-link').onclick=()=>{
  const link=location.origin+location.pathname+'?convite='+encodeURIComponent(CC_CLOUD_STATE.invite?.token||'');
  ccCopyWithFeedback(q('#cc-copy-link'),link,'Copiar link','Não foi possível copiar automaticamente. Selecione e copie o link.');
};
document.querySelectorAll('[data-cc-approve]').forEach(b=>b.onclick=()=>ccRun(ccReviewInviteRequest(b.dataset.ccApprove,true),'Entrada aprovada. O segundo aparelho já pode se vincular.'));
document.querySelectorAll('[data-cc-reject]').forEach(b=>b.onclick=()=>ccRun(ccReviewInviteRequest(b.dataset.ccReject,false),'Pedido recusado.'));
  if(typeof ccTurnstileMount==='function')ccTurnstileMount();
}
