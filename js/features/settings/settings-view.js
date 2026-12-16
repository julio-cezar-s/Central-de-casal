// Apresentação da área Opções: preferências, lembretes e informações do aparelho.
// Dependências globais: S, esc, dDias, today, iso, vDis, ccCloudPanel,
// versionInfoMarkup, VER. Estado, persistência e eventos permanecem em js/script.js.

function vSince(){return `<h2 style="margin-top:26px">💞 Contagem de dias</h2><p class="sub" style="margin-top:0">Hoje: ${dDias()} ${dDias()===1?'dia':'dias'} acompanhando juntos. Ajuste a data de início se quiser.</p><label for="dsn">Início da contagem</label><input type="date" id="dsn" value="${S.since}" max="${iso(today())}">`}
function vVer(){return versionInfoMarkup(VER,esc)}

function vReconf(){return `<h2 style="margin-top:26px">👤 Este aparelho</h2><p class="sub" style="margin-top:0">${esc(S.name||'')}${S.age?', '+esc(S.age)+' anos':''} · ${S.role==='ela'?'registrando':'acompanhando'}. A área de cada um fica separada.</p>${S.pin?'<label for="rcp">PIN para refazer a configuração</label><input type="password" id="rcp" inputmode="numeric" maxlength="6" autocomplete="off">':''}<button class="ghost" id="rcfg" style="margin-top:12px;width:100%;padding:12px">Refazer a configuração inicial</button><p class="mini" style="margin:6px 0 0">Seus registros são mantidos. Só muda quem usa este aparelho.${S.pin?'':' Defina um PIN na aba Intimidade para proteger esta opção.'}</p>`}
function vPers(){const R=S.rem,pm='Notification'in window?Notification.permission:'denied',ck=(i,v,t)=>`<label style="display:flex;gap:10px;align-items:center;margin-top:14px"><input type="checkbox" id="${i}" style="width:auto" ${v?'checked':''}>${t}</label>`;
return `<h2 style="margin-top:26px">📱 Nome deste aparelho</h2>${CC_CLOUD_STATE.phase==='linked'?`<p class="sub" style="margin-top:0">Escolha um nome para identificar somente este celular no aparelho da outra pessoa.</p><label for="cc-device-name">Nome do aparelho</label><input id="cc-device-name" maxlength="32" value="${esc(CC_CLOUD_STATE.deviceName||'')}" placeholder="Ex.: Celular do Julio"><button class="ghost" id="cc-save-device-name" style="width:100%;margin-top:8px">Salvar nome do aparelho</button><div style="margin-top:8px">${(CC_CLOUD_STATE.devices||[]).map(d=>`<p class="mini" style="margin:5px 0">${d.is_current?'Este aparelho':'Outro aparelho'}: <b>${esc(d.name)}</b></p>`).join('')}</div>`:`<p class="mini" style="margin-top:0">Conecte este aparelho ao espaço do casal para definir o nome que será exibido no outro celular.</p>` }<h2 style="margin-top:22px">Tema</h2><div class="seg">${[['auto','Automático'],['light','Claro'],['dark','Escuro']].map(x=>`<button aria-pressed="${S.theme===x[0]}" data-th="${x[0]}">${x[1]}</button>`).join('')}</div><h2 style="margin-top:22px">Lembretes</h2><p class="sub" style="margin-top:0">Os lembretes aparecem enquanto o app estiver aberto. Se o celular não permitir notificação, o aviso aparece aqui dentro.</p>${ck('rpm',R.pm,'Avisar antes da menstruação')}<label for="rd">Quantos dias antes</label><input type="number" id="rd" min="1" max="7" value="${R.days}" style="width:100px">${ck('rpl',R.pl,'Lembrar da pílula (quem registra)')}<label for="rt">Horário da pílula</label><input type="time" id="rt" value="${R.pt}" style="width:140px">${ck('rck',R.ck,'Lembrar do check-in de humor (quem registra)')}<label for="rct">Horário do check-in</label><input type="time" id="rct" value="${R.ct||'21:00'}" style="width:140px">${ck('ral',R.al,'Avisar quando chegar alerta, registro ou recado do outro')}<button class="ghost" id="rbt" style="margin-top:14px;width:100%;padding:12px">${pm==='granted'?'🔔 Notificações ativadas · testar':'🔔 Ativar notificações do celular'}</button>`+vSince()+vDis()+vReconf()+vVer()}
function vCfg(){return `<div class="hd"><div><h1>Opções</h1><p class="sub">Nomes, tema e conexão.</p></div><button class="ghost" id="sw">Trocar</button></div>`+vPers()+ccCloudPanel()}

// Eventos das preferências e dos lembretes da área Opções.
// Dependências globais: S, save, checkRem, toast, notify, render, hp, lkN, lkT, ob, menuOpen, iniOpen.
function bindSettingsPreferences(){
const q=s=>document.querySelector(s);
if(q('#nh'))q('#nh').oninput=e=>{S.her=e.target.value.trim().slice(0,20);save()};
if(q('#nm'))q('#nm').oninput=e=>{S.him=e.target.value.trim().slice(0,20);save()};
document.querySelectorAll('[data-th]').forEach(b=>b.onclick=()=>{S.theme=b.dataset.th;save();render()});
[['rpm','pm'],['rpl','pl'],['ral','al'],['rck','ck']].forEach(([i,k])=>{if(q('#'+i))q('#'+i).onchange=e=>{S.rem[k]=e.target.checked;save();checkRem()}});
if(q('#rd'))q('#rd').onchange=e=>{S.rem.days=Math.min(7,Math.max(1,+e.target.value||2));save()};
if(q('#rt'))q('#rt').onchange=e=>{S.rem.pt=e.target.value||'20:00';save()};
if(q('#rct'))q('#rct').onchange=e=>{S.rem.ct=e.target.value||'21:00';save()};
if(q('#rbt'))q('#rbt').onclick=async()=>{if(!('Notification'in window)){toast('Este navegador não permite notificações');return}try{await Notification.requestPermission()}catch(e){}notify('Nosso Ciclo','Pronto! Os lembretes vão aparecer assim.');render()};
if(q('#dsn'))q('#dsn').onchange=e=>{const v=e.target.value;if(v&&v<=iso(today())){S.since=v;save();render();toast('Contagem ajustada')}};
if(q('#rcfg'))q('#rcfg').onclick=()=>{const now=Date.now();if(S.pin){if(now<lkT){toast('Aguarde alguns segundos para tentar de novo');return}const v=(q('#rcp')||{}).value||'';if(hp(v,S.pin.s)!==S.pin.h){lkN++;if(lkN>=5){lkN=0;lkT=now+30000}toast('PIN incorreto');return}lkN=0}if(!confirm('Refazer a configuração inicial? Seus registros serão mantidos.'))return;S.setup=false;ob=null;menuOpen=false;iniOpen=false;save();render();scrollTo(0,0)};

}
