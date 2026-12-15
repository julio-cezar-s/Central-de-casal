function bindAppLifecycle(onVisibilityChange,onEscape){
document.addEventListener('visibilitychange',onVisibilityChange);
document.addEventListener('keydown',event=>{if(event.key==='Escape')onEscape()});
}
