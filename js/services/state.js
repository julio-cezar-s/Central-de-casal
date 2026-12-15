function initializeState(S,today,iso){
if(!Array.isArray(S.alerts))S.alerts=[];
if(!S.me)S.me=[];if(!S.ev)S.ev=[];if(!S.hist)S.hist=[];if(!S.ag)S.ag=[];if(!S.int)S.int=[];if(!S.dt)S.dt=[];if(!S.ideas)S.ideas=[];if(!S.ck)S.ck={};if(!S.rec)S.rec=[];if(!S.dis)S.dis={auto:false,nt:false,name:'',fab:true};if(!S.since){const t=iso(today()),L=[...S.alerts.map(x=>x.date),...S.me.map(x=>x.date),...S.ev.map(x=>x.date),...S.int.map(x=>x.date),...Object.keys(S.ck),...S.rec.map(x=>x.date)].filter(d=>typeof d==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(d)&&d<=t).sort();S.since=L[0]||t}if(!S.lib)S.lib={};if(!S.libSh)S.libSh={ela:true,ele:true};if(!S.fired)S.fired={};if(!S.theme)S.theme='auto';if(S.auto===undefined)S.auto=false;if(!S.rem)S.rem={pm:false,days:2,pl:false,pt:'20:00',al:true};
}
