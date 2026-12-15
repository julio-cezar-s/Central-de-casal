const addD=(d,n)=>{const x=new Date(d);x.setDate(x.getDate()+n);return x};
const fd=d=>d.split('-').reverse().join('/');
const hp=(p,sl)=>{let h=5381;const t=sl+p;for(let i=0;i<t.length;i++)h=((h<<5)+h+t.charCodeAt(i))>>>0;return h.toString(36)};
