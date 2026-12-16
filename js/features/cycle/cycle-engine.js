/* Motor de cálculos do ciclo menstrual.
 * Responsabilidade: estimativas, histórico, fases, padrões e classificações do ciclo.
 * Dependências globais: S (estado inicializado em js/script.js), DAY, iso, parse, today, addD, save.
 * Este módulo não renderiza telas nem registra eventos de interface.
 */
const FX={est:2,doe:3,rem:2,via:2,son:1,esq:3,dia:3};
function shiftOf(a){const C=S.cycle,ovB=C-14,pre={},post={},todayIso=iso(today());
S.ev.forEach(e=>{const w=FX[e.type];if(!w||typeof e.date!=='string'||e.date>todayIso)return;const dn=Math.round((parse(e.date)-a)/DAY);if(dn<0||dn>=C+10)return;(dn+1<=ovB?pre:post)[e.type]=w});
Object.keys(pre).forEach(k=>delete post[k]);
const p=Math.min(10,Object.values(pre).reduce((x,y)=>x+y,0)),q=Math.min(10-p,Object.values(post).reduce((x,y)=>x+y,0));
return{pre:p,post:q,why:[...Object.keys(pre),...Object.keys(post)]}}
function cycles(upTo){const R=[];let s=parse(S.last),g=0;while(g++<80){const h=shiftOf(s),L=S.cycle+h.pre+h.post;R.push({s,L,pre:h.pre,sh:h.pre+h.post,why:h.why});s=addD(s,L);if(s>upTo)break}return R}
function info(d){const C=S.cycle,l=parse(S.last),now=today();if(d<l){const starts=[...new Set([...S.hist,S.last])].filter(x=>typeof x==='string'&&x.length===10&&iso(parse(x))===x).sort(),previous=starts.filter(x=>parse(x)<=d);if(!previous.length){const diff=Math.round((d-l)/DAY);return{n:(((diff%C)+C)%C)+1,L:C,pre:0,sh:0,why:[]}}const s=parse(previous[previous.length-1]),diff=Math.round((d-s)/DAY),next=starts.find(x=>parse(x)>s),L=next?Math.round((parse(next)-s)/DAY):C;return{n:diff+1,L,pre:0,sh:0,why:[]}}if(d<=now){const h=shiftOf(l),L=C+h.pre+h.post;return{n:Math.round((d-l)/DAY)+1,L,pre:h.pre,sh:h.pre+h.post,why:h.why}}const R=cycles(d),c=R[R.length-1];return{n:Math.round((d-c.s)/DAY)+1,L:c.L,pre:c.pre,sh:c.sh,why:c.why}}
const cd=d=>info(d).n;
const PH=['Menstruação','Folicular','Meio do ciclo','Lútea','TPM'],SGRP={cor:['Dor de cabeça','Cólica','Cansaço','Inchaço'],hum:['Estresse','Irritação','Choro fácil','Desejo de doce']};
function cDay(d){const st=[...new Set([...S.hist,S.last])].sort();let i=-1;for(let k=0;k<st.length;k++)if(st[k]<=d)i=k;if(i<0)return null;const n=Math.round((parse(d)-parse(st[i]))/DAY)+1,L=i<st.length-1?Math.round((parse(st[i+1])-parse(st[i]))/DAY):S.cycle;if(L<15||L>60||n>L+3)return null;return{n:Math.min(n,L),L}}
function fasePh(n,L){const ov=L-14;if(n<=S.period)return 0;if(n>L-7)return 4;if(n>=ov-5&&n<=ov+1)return 2;return n<ov-5?1:3}
function pat(g){const keys=g==='cor'?SGRP.cor:g==='hum'?SGRP.hum:[...SGRP.cor,...SGRP.hum],pts=[];S.alerts.forEach(a=>{const c=cDay(a.date);if(!c)return;a.sint.forEach(z=>{if(keys.includes(z))pts.push({s:z,n:c.n,L:c.L,lvl:a.lvl,ph:fasePh(c.n,c.L),back:c.L-c.n})})});return pts}
function peak(pts){const f=pts.filter(x=>x.lvl===3);if(f.length<3)return null;const cnt={};f.forEach(x=>{cnt[x.back]=(cnt[x.back]||0)+1});let best=0,bk=0;for(let k=0;k<=12;k++){const v=(cnt[k]||0)+(cnt[k+1]||0);if(v>best){best=v;bk=k}}
if(best>=3&&best/f.length>=.5)return{t:'tpm',k:bk,best,tot:f.length};const ini=f.filter(x=>x.n<=2).length;if(ini>=3&&ini/f.length>=.5)return{t:'ini',best:ini,tot:f.length};return null}
const peakNow=(n,f)=>{const pk=peak(pat('all'));return pk&&((pk.t==='tpm'&&f>=pk.k-1&&f<=pk.k+1)||(pk.t==='ini'&&n<=2))?['📊 Pelos registros dela, os sintomas fortes costumam vir por volta de agora. Fique atento e antecipe o cuidado.']:[]};
function stats(){const st=[...new Set([...S.hist,S.last])].sort(),L=[];for(let i=1;i<st.length;i++)L.push({a:st[i-1],b:st[i],d:Math.round((parse(st[i])-parse(st[i-1]))/DAY)});const out=L.filter(x=>x.d<15||x.d>60).length,ok=L.filter(x=>x.d>=15&&x.d<=60).slice(-6).map(x=>x.d),n=ok.length;return{L,n,out,avg:n?Math.round(ok.reduce((x,y)=>x+y,0)/n):0,min:n?Math.min(...ok):0,max:n?Math.max(...ok):0}}
function lateDays(){const t=today(),l=parse(S.last);if(t<l)return 0;const h=shiftOf(l);return Math.round((t-addD(l,S.cycle+h.pre+h.post))/DAY)}
const kindRaw=(n,pre=0)=>{const ov=S.cycle-14+pre;if(n<=S.period)return'p';if(n===ov)return'o';if(n>=ov-5&&n<=ov+1)return'f';return''};
const kind=(n,pre=0)=>{const k=kindRaw(n,pre);return S.pill&&(k==='o'||k==='f')?'':k};
const fase=(n,pre=0)=>{const ov=S.cycle-14+pre;if(n<=S.period)return'Menstruação';if(!S.pill&&n===ov)return'Ovulação estimada';if(!S.pill&&n>=ov-5&&n<=ov+1)return'Janela fértil estimada';return n<ov?'Fase folicular':'Fase lútea (TPM)'};
function band(){const ls=stats().L.map(x=>x.d).filter(d=>d>=15&&d<=60).slice(-6);if(ls.length<2)return{n:ls.length,w:0,irr:false};const mn=Math.min(...ls),mx=Math.max(...ls),sp=mx-mn;return{n:ls.length,mn,mx,irr:sp>=4,w:Math.min(7,Math.max(1,Math.round(sp/2)))}}
function wSet(){const b=band(),r=new Set(),t=iso(today());if(b.w){const c=nextPeriod();for(let i=-b.w;i<=b.w;i++){const d=iso(addD(c,i));if(d>=t)r.add(d)}}return r}
function cycleEstimateBasis(){const st=stats();if(st.n<2)return 'Estimativa inicial com duração atualmente definida de '+S.cycle+' dias; histórico insuficiente.';if(S.auto)return 'Estimativa pela média dos últimos intervalos válidos ('+S.cycle+' dias).';return 'Estimativa com duração atualmente definida de '+S.cycle+' dias; cálculo automático desativado.'}
function nextPeriod(){const l=parse(S.last),h=shiftOf(l);return addD(l,S.cycle+h.pre+h.post)}
const col=k=>k==='p'?'var(--per)':k==='o'?'var(--ovu)':k==='f'?'var(--fer)':'var(--ln)';

function syncAutoCycle(){if(!S.auto)return;const st=stats();if(st.n>=2)S.cycle=Math.min(40,Math.max(21,st.avg))}

function setStart(d){const t=iso(today());if(!d||d>t)return 'inv';if(d===S.last||S.hist.includes(d))return 'dup';
if(d>S.last){if(!S.hist.includes(S.last))S.hist.push(S.last);S.last=d}
else S.hist.push(d);
syncAutoCycle();save();return 'ok'}
