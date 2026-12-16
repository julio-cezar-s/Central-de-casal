(function (root) {
  "use strict";

  const VERSION = 1;
  const RECOVERY_BYTES = 32;

  function engine() {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    return root.CCCrypto;
  }

  function toBase64Url(bytes) {
    let binary = "";
    for (let i = 0; i < bytes.length; i += 1) binary += String.fromCharCode(bytes[i]);
    return root.btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  }

  function fromBase64Url(value) {
    if (typeof value !== "string" || !/^[A-Za-z0-9_-]{43}$/.test(value)) {
      throw new Error("Código de recuperação inválido.");
    }
    const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
    const binary = root.atob(base64 + "=");
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
    if (bytes.length !== RECOVERY_BYTES) throw new Error("Código de recuperação inválido.");
    return bytes;
  }

  function validateVault(vault) {
    if (!vault || vault.version !== VERSION ||
        !vault.passwordEnvelope || !vault.recoveryEnvelope) {
      throw new Error("Cofre de chaves inválido ou incompatível.");
    }
  }

  async function createVault(masterPassword) {
    const crypto = engine();
    const dataKey = await crypto.generateDataKey();
    const recoveryCode = toBase64Url(crypto.randomBytes(RECOVERY_BYTES));
    const [passwordEnvelope, recoveryEnvelope] = await Promise.all([
      crypto.createKeyEnvelope(masterPassword, dataKey),
      crypto.createKeyEnvelope(recoveryCode, dataKey)
    ]);
    return {
      vault: { version: VERSION, passwordEnvelope, recoveryEnvelope },
      recoveryCode,
      dataKey
    };
  }

  async function unlockWithPassword(masterPassword, vault) {
    validateVault(vault);
    return engine().openKeyEnvelope(masterPassword, vault.passwordEnvelope);
  }

  async function unlockWithRecovery(recoveryCode, vault) {
    validateVault(vault);
    fromBase64Url(recoveryCode);
    return engine().openKeyEnvelope(recoveryCode, vault.recoveryEnvelope);
  }

  async function changeMasterPassword(dataKey, newPassword) {
    return engine().createKeyEnvelope(newPassword, dataKey);
  }

  async function rotateRecoveryCode(dataKey) {
    const crypto = engine();
    const recoveryCode = toBase64Url(crypto.randomBytes(RECOVERY_BYTES));
    const recoveryEnvelope = await crypto.createKeyEnvelope(recoveryCode, dataKey);
    return { recoveryCode, recoveryEnvelope };
  }

  function replacePasswordEnvelope(vault, passwordEnvelope) {
    validateVault(vault);
    if (!passwordEnvelope || passwordEnvelope.version !== 1 ||
        passwordEnvelope.algorithm !== "AES-GCM-256") {
      throw new Error("Novo envelope de senha inválido.");
    }
    return { ...vault, passwordEnvelope };
  }

  function replaceRecoveryEnvelope(vault, recoveryEnvelope) {
    validateVault(vault);
    if (!recoveryEnvelope || recoveryEnvelope.version !== 1 ||
        recoveryEnvelope.algorithm !== "AES-GCM-256") {
      throw new Error("Novo envelope de recuperação inválido.");
    }
    return { ...vault, recoveryEnvelope };
  }

  root.CCKeyVault = Object.freeze({
    version: VERSION,
    createVault,
    unlockWithPassword,
    unlockWithRecovery,
    changeMasterPassword,
    rotateRecoveryCode,
    replacePasswordEnvelope,
    replaceRecoveryEnvelope
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
