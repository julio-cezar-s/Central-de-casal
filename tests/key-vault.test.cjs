const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/key-vault.js");

const vaultApi = globalThis.CCKeyVault;

test("cofre: senha mestra, código de recuperação e rotação", async () => {
  assert.ok(vaultApi);
  const password = "Senha-mestra-de-teste-2026";
  const created = await vaultApi.createVault(password);

  assert.equal(created.vault.version, 1);
  assert.equal(created.recoveryCode.length, 43);
  assert.equal(JSON.stringify(created.vault).includes(password), false);
  assert.equal(JSON.stringify(created.vault).includes(created.recoveryCode), false);

  const fromPassword = await vaultApi.unlockWithPassword(password, created.vault);
  const fromRecovery = await vaultApi.unlockWithRecovery(created.recoveryCode, created.vault);
  assert.deepEqual(fromPassword, created.dataKey);
  assert.deepEqual(fromRecovery, created.dataKey);

  await assert.rejects(
    vaultApi.unlockWithPassword("senha incorreta", created.vault),
    /Não foi possível desbloquear/
  );
  await assert.rejects(
    vaultApi.changeMasterPassword(fromRecovery, "curta"),
    /pelo menos 12 caracteres/
  );
  await assert.rejects(
    vaultApi.unlockWithRecovery("codigo-invalido", created.vault),
    /Código de recuperação inválido/
  );

  const newPasswordEnvelope = await vaultApi.changeMasterPassword(fromRecovery, "Nova-senha-mestra-2026");
  const updatedPasswordVault = vaultApi.replacePasswordEnvelope(created.vault, newPasswordEnvelope);
  assert.deepEqual(
    await vaultApi.unlockWithPassword("Nova-senha-mestra-2026", updatedPasswordVault),
    created.dataKey
  );
  await assert.rejects(
    vaultApi.unlockWithPassword(password, updatedPasswordVault),
    /Não foi possível desbloquear/
  );

  const rotated = await vaultApi.rotateRecoveryCode(fromPassword);
  const updatedRecoveryVault = vaultApi.replaceRecoveryEnvelope(updatedPasswordVault, rotated.recoveryEnvelope);
  assert.deepEqual(
    await vaultApi.unlockWithRecovery(rotated.recoveryCode, updatedRecoveryVault),
    created.dataKey
  );
  await assert.rejects(
    vaultApi.unlockWithRecovery(created.recoveryCode, updatedRecoveryVault),
    /Não foi possível desbloquear/
  );
});
