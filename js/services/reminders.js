/*
 * Avaliação dos lembretes do aplicativo.
 * Dependências globais: S, DAY, MS, today, iso, pad, save, notify,
 * nextPeriod, band, cycleEstimateBasis, dDias, dtNext, dtTitle,
 * sugAl, nmR e sugMe.
 * O controlador mantém a entrega (notify) e agenda as execuções.
 */
function checkRem(){if(!S.role||!S.setup||S.role==='eu')return;const R=S.rem,t=today(),k=iso(t),n=new Date(),hm=pad(n.getHours())+':'+pad(n.getMinutes());Object.keys(S.fired).forEach(x=>{if(!x.includes(k))delete S.fired[x]});
const go=(id,b)=>{if(S.fired[id])return;S.fired[id]=1;save();notify('Nosso Ciclo',b)};
if(R.pm){const f=Math.round((nextPeriod()-t)/DAY),b=band();if(f>=0&&f-b.w<=R.days){const msg=b.irr?'pode começar entre '+Math.max(0,f-b.w)+' e '+(f+b.w)+' dias.':f===0?'pode começar hoje, segundo a estimativa.':'pode começar em cerca de '+f+(f===1?' dia.':' dias.');go('pm'+k,cycleEstimateBasis()+' A menstruação '+msg)}}
if(R.ck&&S.role==='ela'&&hm>=(R.ct||'21:00')&&!S.ck[k])go('ck'+k,'Como foi o seu dia? Faça o check-in de humor 🙂');
if(R.pl&&S.pill&&S.role==='ela'&&hm>=R.pt&&!S.ev.some(e=>e.type==='pil'&&e.date===k))go('pl'+k,'Hora da pílula 💊');
{const d=dDias();if(d>0&&(MS.includes(d)||d%365===0))go('ms'+k,'🎉 '+(d%365===0?(d/365)+(d===365?' ano':' anos'):d+' dias')+' acompanhando juntos!')}
S.dt.forEach(x=>{const c=dtNext(x);if(!c)return;const n=Math.round((c-t)/DAY);if(n===0||n===1)go('dt'+x.id+k,(n===0?'Hoje é ':'Amanhã é ')+dtTitle(x)+' 🎉')});
S.ag.filter(x=>!x.done&&x.date<=k&&(x.end||x.date)>=k&&(!x.h||hm>=x.h)).forEach(x=>go('ag'+x.id+k,(x.t==='via'?'Viagem: ':x.t==='tar'?'Tarefa: ':'Hoje: ')+x.ti));
const nv=S.alerts.filter(a=>!a.seen).length;if(R.al&&S.role==='ele'&&nv){const a0=S.alerts.filter(a=>!a.seen).sort((a,b)=>b.lvl-a.lvl)[0];go('al'+k+nv,(a0.lvl===3?'🚨 Alerta forte: ':'Alerta: ')+a0.sint.join(', ')+(nv>1?' (+'+(nv-1)+')':'')+'. '+(sugAl(a0).items[0]||'').replace(/^\S+\s/,''))}
if(R.al&&(S.role==='ela'||S.role==='ele')){const o=S.role==='ela'?'ele':'ela',r0=S.rec.filter(x=>x.from===o&&!x.seen).slice(-1)[0];if(r0)go('rc'+r0.id+k,'💌 '+nmR(o)+': '+r0.txt)}
const nd=S.me.filter(e=>!e.seen).length;if(R.al&&S.role==='ela'&&nd){const e0=S.me.find(e=>!e.seen);go('me'+k+nd,'Ele registrou como está'+(e0.sint.length?': '+e0.sint.join(', '):'')+'. '+(sugMe(e0)[0]||'').replace(/^\S+\s/,''))}}
