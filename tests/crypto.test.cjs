const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");

const cryptoEngine = globalThis.CCCrypto;

test("motor criptográfico: envelope, senha incorreta, criptografia e integridade", async () => {
  assert.ok(cryptoEngine, "API global não foi inicializada");
  assert.equal(cryptoEngine.version, 1);
  assert.equal(cryptoEngine.kdfIterations, 600000);

  const password = "Senha-mestra-de-teste-2026";
  const dataKey = await cryptoEngine.generateDataKey();
  assert.equal(dataKey.length, 32);

  const envelope = await cryptoEngine.createKeyEnvelope(password, dataKey);
  assert.equal(envelope.algorithm, "AES-GCM-256");
  assert.equal(envelope.kdf, "PBKDF2-SHA256");
  assert.equal(envelope.iterations, 600000);
  assert.equal(envelope.salt.length > 0, true);
  assert.equal(envelope.iv.length > 0, true);
  assert.equal(envelope.ciphertext.length > 0, true);
  assert.equal(JSON.stringify(envelope).includes(password), false);

  const recoveredKey = await cryptoEngine.openKeyEnvelope(password, envelope);
  assert.deepEqual(recoveredKey, dataKey);
  await assert.rejects(
    cryptoEngine.openKeyEnvelope("Senha-incorreta-de-teste", envelope),
    /Não foi possível desbloquear/
  );

  const context = "local-state:test-record";
  const plaintext = JSON.stringify({ message: "conteúdo privado de teste", value: 42 });
  const encrypted = await cryptoEngine.encryptText(recoveredKey, plaintext, context);
  assert.notEqual(JSON.stringify(encrypted).includes("conteúdo privado"), true);
  assert.equal(await cryptoEngine.decryptText(recoveredKey, encrypted, context), plaintext);

  await assert.rejects(
    cryptoEngine.decryptText(recoveredKey, encrypted, "different-context"),
    /Falha na autenticação/
  );

  const tampered = {
    ...encrypted,
    ciphertext: (encrypted.ciphertext[0] === "A" ? "B" : "A") + encrypted.ciphertext.slice(1)
  };
  await assert.rejects(
    cryptoEngine.decryptText(recoveredKey, tampered, context),
    /Falha na autenticação/
  );
});
