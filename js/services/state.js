function initializeState(S,today,iso){
const lists=['alerts','me','ev','hist','ag','int','dt','ideas','rec'];
lists.forEach(key=>{if(!Array.isArray(S[key]))S[key]=[]});
const objectDefaults={ck:{},dis:{auto:false,nt:false,name:'',fab:true},lib:{},libSh:{ela:true,ele:true},fired:{},rem:{pm:false,days:2,pl:false,pt:'20:00',al:true}};
Object.keys(objectDefaults).forEach(key=>{
const current=S[key];
S[key]=current&&typeof current==='object'&&!Array.isArray(current)?Object.assign({},objectDefaults[key],current):Object.assign({},objectDefaults[key]);
});
if(!S.since){const t=iso(today()),L=[...S.alerts.map(x=>x.date),...S.me.map(x=>x.date),...S.ev.map(x=>x.date),...S.int.map(x=>x.date),...Object.keys(S.ck),...S.rec.map(x=>x.date)].filter(d=>typeof d==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(d)&&d<=t).sort();S.since=L[0]||t}
if(!S.theme)S.theme='auto';
if(S.auto===undefined)S.auto=false;
}
