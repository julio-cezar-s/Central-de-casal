function applyAppTheme(theme){const root=document.documentElement;if(theme==='dark'||theme==='light')root.dataset.theme=theme;else delete root.dataset.theme}
