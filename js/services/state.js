function initializeState(S,today,iso){
const lists=['alerts','me','ev','hist','ag','int','dt','ideas','rec'];
lists.forEach(key=>{if(!Array.isArray(S[key]))S[key]=[]});
S.alerts=S.alerts.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({sint:[],lvl:1,note:'',date:S.last,time:'12:00',seen:false},item,{sint:Array.isArray(item.sint)?item.sint.filter(value=>typeof value==='string'):[]}));
S.me=S.me.filter(item=>item&&typeof item==='object'&&!Array.isArray(item)).map(item=>Object.assign({sint:[],mot:[],need:[],lvl:0,note:'',date:S.last,time:'12:00',seen:false},item,{sint:Array.isArray(item.sint)?item.sint.filter(value=>typeof value==='string'):[],mot:Array.isArray(item.mot)?item.mot.filter(value=>typeof value==='string'):[],need:Array.isArray(item.need)?item.need.filter(value=>typeof value==='string'):[]}));
const objectDefaults={ck:{},dis:{auto:false,nt:false,name:'',fab:true},lib:{},libSh:{ela:true,ele:true},fired:{},rem:{pm:false,days:2,pl:false,pt:'20:00',al:true}};
Object.keys(objectDefaults).forEach(key=>{
const current=S[key];
S[key]=current&&typeof current==='object'&&!Array.isArray(current)?Object.assign({},objectDefaults[key],current):Object.assign({},objectDefaults[key]);
});
const validDate=value=>{
if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
const parts=value.split('-').map(Number),date=new Date(parts[0],parts[1]-1,parts[2]);
return date.getFullYear()===parts[0]&&date.getMonth()===parts[1]-1&&date.getDate()===parts[2];
};
if(!validDate(S.last)){const fallback=today();fallback.setDate(fallback.getDate()-11);S.last=iso(fallback)}
const cycle=Number(S.cycle);
S.cycle=Number.isInteger(cycle)&&cycle>=21&&cycle<=45?cycle:28;
const period=Number(S.period);
S.period=Number.isInteger(period)&&period>=2&&period<=10&&period<S.cycle?period:5;
if(!validDate(S.since)){const t=iso(today()),L=[...S.alerts.map(x=>x&&x.date),...S.me.map(x=>x&&x.date),...S.ev.map(x=>x&&x.date),...S.int.map(x=>x&&x.date),...Object.keys(S.ck),...S.rec.map(x=>x&&x.date)].filter(d=>validDate(d)&&d<=t).sort();S.since=L[0]||t}
if(!S.theme)S.theme='auto';
if(S.auto===undefined)S.auto=false;
}
