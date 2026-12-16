(function (root) {
  "use strict";

  const APP_SCRIPT = "js/script.js";
  const app = document.getElementById("app");
  let recoveryCode = "";

  function escapeHtml(value) {
    return String(value).replace(/[&<>"']/g, character => ({
      "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    }[character]));
  }

  function shell(content) {
    document.querySelector("nav").style.display = "none";
    app.innerHTML = '<section class="secure-gate"><div class="secure-gate-mark">🔒</div>' + content + '</section>';
  }

  function message(value) {
    const node = document.getElementById("secure-error");
    if (node) node.textContent = value;
  }

  function formForExisting() {
    shell('<h1>Central protegida</h1><p class="sub">Digite sua senha mestra para desbloquear os dados deste aparelho.</p><form id="secure-unlock"><label for="secure-password">Senha mestra</label><input id="secure-password" type="password" minlength="12" autocomplete="current-password" required><button class="cta" type="submit">Desbloquear</button></form><button class="ghost secure-link" id="secure-forgot" type="button">Esqueci minha senha / tenho código de recuperação</button><p id="secure-error" class="secure-error" role="alert"></p>');
    document.getElementById("secure-unlock").addEventListener("submit", async event => {
      event.preventDefault();
      const password = document.getElementById("secure-password").value;
      try {
        await root.CCSecureVault.unlock(password);
        await finishUnlock();
      } catch (error) { message(error.message || "Não foi possível desbloquear."); }
    });
    document.getElementById("secure-forgot").addEventListener("click", recoveryForm);
  }

  function recoveryForm() {
    shell('<h1>Recuperar acesso</h1><p class="sub">Use o código de recuperação de 43 caracteres salvo quando o cofre foi criado. O Google não substitui esse código: ele identifica a conta, mas não descriptografa seus dados.</p><label for="secure-recovery">Código de recuperação</label><input id="secure-recovery" autocomplete="off" spellcheck="false"><label for="secure-new-password">Nova senha mestra</label><input id="secure-new-password" type="password" minlength="12" autocomplete="new-password"><label for="secure-new-confirm">Repita a nova senha</label><input id="secure-new-confirm" type="password" minlength="12" autocomplete="new-password"><button class="cta" id="secure-recover" type="button">Recuperar e desbloquear</button><button class="ghost secure-link" id="secure-back" type="button">Voltar</button><p id="secure-error" class="secure-error" role="alert"></p>');
    document.getElementById("secure-back").onclick = formForExisting;
    document.getElementById("secure-recover").onclick = async () => {
      const code = document.getElementById("secure-recovery").value.trim();
      const password = document.getElementById("secure-new-password").value;
      const confirm = document.getElementById("secure-new-confirm").value;
      if (password.length < 12) return message("A nova senha precisa ter pelo menos 12 caracteres.");
      if (password !== confirm) return message("As senhas não são iguais.");
      try {
        await root.CCSecureVault.recover(code, password);
        await finishUnlock();
      } catch (error) { message(error.message || "Não foi possível recuperar o cofre."); }
    };
  }

  function createForm() {
    shell('<h1>Crie sua senha mestra</h1><p class="sub">Ela protegerá os dados armazenados neste aparelho. Use pelo menos 12 caracteres e não reutilize a senha do Google.</p><form id="secure-create"><label for="secure-password">Nova senha mestra</label><input id="secure-password" type="password" minlength="12" autocomplete="new-password" required><label for="secure-confirm">Repita a senha</label><input id="secure-confirm" type="password" minlength="12" autocomplete="new-password" required><button class="cta" type="submit">Criar proteção</button></form><p id="secure-error" class="secure-error" role="alert"></p>');
    document.getElementById("secure-create").addEventListener("submit", async event => {
      event.preventDefault();
      const password = document.getElementById("secure-password").value;
      const confirm = document.getElementById("secure-confirm").value;
      if (password.length < 12) return message("Use pelo menos 12 caracteres.");
      if (password !== confirm) return message("As senhas não são iguais.");
      try {
        const result = await root.CCSecureVault.create(password);
        recoveryCode = result.recoveryCode;
        recoveryFormDisplay();
      } catch (error) { message(error.message || "Não foi possível criar o cofre."); }
    });
  }

  function recoveryFormDisplay() {
    shell('<h1>Guarde seu código de recuperação</h1><p class="sub">Este código é a única forma de recuperar a chave se esquecer a senha. Ele não será enviado ao Supabase. Guarde-o fora deste aparelho.</p><div class="secure-recovery-code" id="secure-code">' + escapeHtml(recoveryCode) + '</div><button class="ghost" id="secure-copy" type="button">Copiar código</button><label class="secure-check"><input id="secure-saved" type="checkbox"> Guardei o código em outro local seguro.</label><button class="cta" id="secure-continue" type="button" disabled>Continuar</button><p id="secure-error" class="secure-error" role="alert"></p>');
    document.getElementById("secure-copy").onclick = async () => {
      try { await navigator.clipboard.writeText(recoveryCode); message("Código copiado. Guarde-o fora deste aparelho."); }
      catch (error) { message("Selecione e copie o código manualmente."); }
    };
    const checkbox = document.getElementById("secure-saved");
    const button = document.getElementById("secure-continue");
    checkbox.onchange = () => { button.disabled = !checkbox.checked; };
    button.onclick = async () => {
      try { await finishUnlock(); }
      catch (error) { message(error.message || "Não foi possível concluir a migração."); }
    };
  }

  async function finishUnlock() {
    if (recoveryCode) {
      await root.CCSecureVault.activatePreparedCreation();
    }
    root.CC_SECURE_MODE = true;
    if (await root.CCSecureVault.migrationNeeded()) await root.CCSecureVault.migrate();
    const verification = await root.CCSecureVault.verifyMigration();
    if (!verification.safeToSwitch) throw new Error("A migração não foi verificada. Os originais foram preservados.");
    // Preserve legacy copies until the user manually validates the encrypted
    // data and recovery on this device. Cleanup must be a separate explicit step.
    root.__CC_BOOT_STATE = await root.CCSecureStorage.get("ciclo-v1");
    root.CC_SECURE_UNLOCKED = true;
    if (recoveryCode) recoveryCode = "";
    const script = document.createElement("script");
    script.src = APP_SCRIPT;
    script.onerror = () => {
      shell('<h1>Não foi possível iniciar</h1><p class="sub">Os dados permanecem criptografados. Recarregue a página para tentar novamente.</p>');
    };
    document.body.appendChild(script);
  }

  async function start() {
    try {
      if (!root.CCSecureVault || !root.CCSecureStorage) throw new Error("Os serviços de proteção não foram carregados.");
      if (root.CCSecureVault.hasVault()) formForExisting();
      else createForm();
    } catch (error) {
      shell('<h1>Proteção indisponível</h1><p class="sub">' + escapeHtml(error.message || "Não foi possível abrir o cofre.") + '</p><p class="secure-error">Nenhum dado foi apagado. Atualize a página ou tente novamente mais tarde.</p>');
    }
  }

  start();
}(window));
