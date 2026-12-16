function initializeState(S,today,iso){
const lists=['alerts','me','ev','hist','ag','int','dt','ideas','rec'];
lists.forEach(key=>{if(!Array.isArray(S[key]))S[key]=[]});
S.alerts=S.alerts.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({sint:[],lvl:1,note:'',date:S.last,time:'12:00',seen:false},item,{sint:Array.isArray(item.sint)?item.sint.filter(value=>typeof value==='string'):[]}));
S.me=S.me.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({sint:[],mot:[],need:[],lvl:0,note:'',date:S.last,time:'12:00',seen:false},item,{sint:Array.isArray(item.sint)?item.sint.filter(value=>typeof value==='string'):[],mot:Array.isArray(item.mot)?item.mot.filter(value=>typeof value==='string'):[],need:Array.isArray(item.need)?item.need.filter(value=>typeof value==='string'):[]}));
const objectDefaults={ck:{},dis:{auto:false,nt:false,name:'',fab:true},lib:{},libSh:{ela:true,ele:true},fired:{},rem:{pm:false,days:2,pl:false,pt:'20:00',al:true,ck:false,ct:'21:00'}};
Object.keys(objectDefaults).forEach(key=>{
const current=S[key];
S[key]=current&&typeof current==='object'&&!Array.isArray(current)?Object.assign({},objectDefaults[key],current):Object.assign({},objectDefaults[key]);
});
const validTime=value=>typeof value==='string'&&/^([01]\d|2[0-3]):[0-5]\d$/.test(value);
['ela','ele'].forEach(role=>{S.libSh[role]=S.libSh[role]!==false});
S.dis.auto=!!S.dis.auto;S.dis.nt=!!S.dis.nt;S.dis.fab=S.dis.fab!==false;S.dis.name=typeof S.dis.name==='string'?S.dis.name.slice(0,20):'';
S.rem.pm=!!S.rem.pm;S.rem.pl=!!S.rem.pl;S.rem.al=S.rem.al!==false;S.rem.ck=!!S.rem.ck;
S.rem.days=Number.isFinite(Number(S.rem.days))?Math.min(7,Math.max(1,Math.round(Number(S.rem.days)))):2;
S.rem.pt=validTime(S.rem.pt)?S.rem.pt:'20:00';S.rem.ct=validTime(S.rem.ct)?S.rem.ct:'21:00';
S.fired=Object.fromEntries(Object.entries(S.fired).filter(([key,value])=>typeof key==='string'&&!!value));
if(S.pin&&!(typeof S.pin==='object'&&!Array.isArray(S.pin)&&typeof S.pin.s==='string'&&S.pin.s.length>0&&typeof S.pin.h==='string'&&S.pin.h.length>0))S.pin=null;
if(!['ela','ele','eu'].includes(S.role))S.role=null;
if(S.adult!==undefined)S.adult=!!S.adult;
const birthDate=S.birthDate;
if(typeof birthDate!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(birthDate)||(()=>{const p=birthDate.split('-').map(Number),d=new Date(p[0],p[1]-1,p[2]);return d.getFullYear()!==p[0]||d.getMonth()!==p[1]-1||d.getDate()!==p[2]||birthDate>iso(today())})())S.birthDate='';
if(S.setup!==undefined)S.setup=!!S.setup;
if(S.auto!==undefined)S.auto=!!S.auto;

const validDate=value=>{
if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
const parts=value.split('-').map(Number),date=new Date(parts[0],parts[1]-1,parts[2]);
return date.getFullYear()===parts[0]&&date.getMonth()===parts[1]-1&&date.getDate()===parts[2];
};
S.ck=Object.fromEntries(Object.entries(S.ck).filter(([date,value])=>validDate(date)&&Number.isInteger(Number(value))&&Number(value)>=1&&Number(value)<=5));
S.lib=Object.fromEntries(Object.entries(S.lib).filter(([date,values])=>validDate(date)&&values&&typeof values==='object'&&!Array.isArray(values)).map(([date,values])=>[date,Object.fromEntries(Object.entries(values).filter(([role,value])=>(role==='ela'||role==='ele')&&Number.isInteger(Number(value))&&Number(value)>=1&&Number(value)<=5).map(([role,value])=>[role,Number(value)]))]).filter(([,values])=>Object.keys(values).length));
if(!validDate(S.last)){const fallback=today();fallback.setDate(fallback.getDate()-11);S.last=iso(fallback)}
const normalizeDate=value=>validDate(value)?value:S.last;
S.alerts=S.alerts.map(item=>Object.assign({},item,{date:normalizeDate(item.date),time:validTime(item.time)?item.time:'12:00',lvl:Number.isInteger(Number(item.lvl))&&Number(item.lvl)>=1&&Number(item.lvl)<=3?Number(item.lvl):1,seen:!!item.seen}));
S.me=S.me.map(item=>Object.assign({},item,{date:normalizeDate(item.date),time:validTime(item.time)?item.time:'12:00',lvl:item.sint.length?(Number.isInteger(Number(item.lvl))&&Number(item.lvl)>=1&&Number(item.lvl)<=3?Number(item.lvl):1):0,seen:!!item.seen}));
S.hist=[...new Set(S.hist.filter(value=>validDate(value)&&value<=iso(today())))].sort();
S.ev=S.ev.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,type:'',sub:'',date:S.last,note:''},item,{date:normalizeDate(item.date)}));
S.ag=S.ag.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,t:'ati',ti:'',date:S.last,end:'',h:'',done:false},item,{date:normalizeDate(item.date),end:item.end?normalizeDate(item.end):'',ti:typeof item.ti==='string'?item.ti:'',h:typeof item.h==='string'?item.h:''}));
S.int=S.int.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,date:S.last,t:'',sub:'',r:0,tags:[],who:'',note:'',idea:''},item,{date:normalizeDate(item.date),tags:Array.isArray(item.tags)?item.tags.filter(value=>typeof value==='string'):[],r:Number.isInteger(Number(item.r))&&Number(item.r)>=0&&Number(item.r)<=5?Number(item.r):0}));
S.dt=S.dt.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,t:'out',ti:'',date:S.last,rep:false},item,{date:normalizeDate(item.date),ti:typeof item.ti==='string'?item.ti:'',rep:!!item.rep}));
S.ideas=S.ideas.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,c:'out',ti:'',note:'',who:'',done:false},item,{ti:typeof item.ti==='string'?item.ti:'',note:typeof item.note==='string'?item.note:'',who:typeof item.who==='string'?item.who:''}));
S.rec=S.rec.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({id:0,from:'',txt:'',date:S.last,time:'12:00',seen:false},item,{txt:typeof item.txt==='string'?item.txt:'',date:normalizeDate(item.date),time:typeof item.time==='string'?item.time:'12:00'}));
const cycle=Number(S.cycle);
S.cycle=Number.isInteger(cycle)&&cycle>=21&&cycle<=45?cycle:28;
const period=Number(S.period);
S.period=Number.isInteger(period)&&period>=2&&period<=10&&period<S.cycle?period:5;
if(!validDate(S.since)){const t=iso(today()),L=[...S.alerts.map(x=>x&&x.date),...S.me.map(x=>x&&x.date),...S.ev.map(x=>x&&x.date),...S.int.map(x=>x&&x.date),...Object.keys(S.ck),...S.rec.map(x=>x&&x.date)].filter(d=>validDate(d)&&d<=t).sort();S.since=L[0]||t}
if(!S.theme)S.theme='auto';
if(S.auto===undefined)S.auto=false;
}
