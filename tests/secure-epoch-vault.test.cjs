const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/secure-records.js");

function makeSecureStorage() {
  const records = new Map();
  const clone = value => JSON.parse(JSON.stringify(value));
  return {
    isUnlocked: () => true,
    put: async (id, value) => { records.set(id, clone(value)); },
    get: async id => records.has(id) ? clone(records.get(id)) : null
  };
}

globalThis.CCSecureStorage = makeSecureStorage();
require("../js/services/secure-epoch-vault.js");
const vault = globalThis.CCSecureEpochVault;
const coupleId = "11111111-1111-4111-8111-111111111111";
const aliceId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const bobId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";

test("cofre de época: cria, armazena e reabre chave sem permitir substituição", async () => {
  await vault.create(coupleId, 1);
  const key = await vault.load(coupleId, 1);
  assert.ok(key && key.type === 'secret' && key.algorithm.name === 'AES-GCM');
  await assert.rejects(vault.create(coupleId, 1), /já possui uma chave/);
  await assert.rejects(vault.save(coupleId, 1, new Uint8Array(32)), /já possui uma chave/);
  assert.equal(await vault.load(coupleId, 2), null);
});

test("cofre de época: exporta envelope para parceiro e importa em outro cofre", async () => {
  const aliceStorage = globalThis.CCSecureStorage;
  await vault.create(coupleId, 7);
  const epochKey = await vault.load(coupleId, 7);
  const wrappingRaw = await globalThis.CCCrypto.generateDataKey();
  const wrappingKey = await globalThis.CCCrypto.importDataKey(wrappingRaw);
  const envelope = await vault.wrapForMember(coupleId, 7, wrappingKey, aliceId, bobId);

  globalThis.CCSecureStorage = makeSecureStorage();
  await vault.acceptEnvelope(coupleId, 7, wrappingKey, envelope, bobId, aliceId);
  const importedKey = await vault.load(coupleId, 7);
  const ciphertext = await globalThis.CCCrypto.encryptText(epochKey, "dados de teste", "epoch-test");
  assert.equal(await globalThis.CCCrypto.decryptText(importedKey, ciphertext, "epoch-test"), "dados de teste");
  await assert.rejects(
    vault.acceptEnvelope(coupleId, 7, wrappingKey, envelope, bobId, aliceId),
    /já possui uma chave local/
  );
  globalThis.CCSecureStorage = aliceStorage;
});
