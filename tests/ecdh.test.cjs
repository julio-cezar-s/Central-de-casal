const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/ecdh.js");

const cryptoEngine = globalThis.CCCrypto;
const ecdh = globalThis.CCEcdh;

test("ECDH: dois participantes derivam a mesma chave sem expor chaves privadas", async () => {
  assert.ok(ecdh);
  assert.equal(ecdh.curve, "P-256");

  const aliceDataKey = await cryptoEngine.generateDataKey();
  const bobDataKey = await cryptoEngine.generateDataKey();
  const [aliceStored, bobStored] = await Promise.all([
    ecdh.createIdentityKeyPair("user-alice", aliceDataKey),
    ecdh.createIdentityKeyPair("user-bob", bobDataKey)
  ]);

  assert.equal(aliceStored.publicKey.kty, "EC");
  assert.equal(aliceStored.publicKey.crv, "P-256");
  assert.equal(Object.hasOwn(aliceStored.publicKey, "d"), false);
  assert.equal(JSON.stringify(aliceStored).includes('"d"'), false);
  assert.equal(JSON.stringify(aliceStored).includes("user-alice"), true);

  const [alicePrivate, bobPrivate] = await Promise.all([
    ecdh.unlockIdentityPrivateKey(aliceDataKey, aliceStored, "user-alice"),
    ecdh.unlockIdentityPrivateKey(bobDataKey, bobStored, "user-bob")
  ]);

  const aliceFingerprint = await ecdh.getPublicKeyFingerprint(aliceStored.publicKey, "user-alice");
  const bobFingerprint = await ecdh.getPublicKeyFingerprint(bobStored.publicKey, "user-bob");
  assert.match(aliceFingerprint, /^[A-F0-9]{64}$/);
  assert.match(bobFingerprint, /^[A-F0-9]{64}$/);

  const coupleId = "couple-test-001";
  const [aliceCoupleKey, bobCoupleKey] = await Promise.all([
    ecdh.deriveCoupleKey(
      alicePrivate, aliceStored.publicKey, bobStored.publicKey,
      "user-alice", "user-bob", coupleId, bobFingerprint
    ),
    ecdh.deriveCoupleKey(
      bobPrivate, bobStored.publicKey, aliceStored.publicKey,
      "user-bob", "user-alice", coupleId, aliceFingerprint
    )
  ]);

  const encrypted = await cryptoEngine.encryptText(
    aliceCoupleKey,
    JSON.stringify({ privateNote: "mensagem compartilhada de teste" }),
    "couple-record:" + coupleId
  );
  assert.equal(
    await cryptoEngine.decryptText(bobCoupleKey, encrypted, "couple-record:" + coupleId),
    JSON.stringify({ privateNote: "mensagem compartilhada de teste" })
  );

  await assert.rejects(
    ecdh.deriveCoupleKey(
      alicePrivate, aliceStored.publicKey, bobStored.publicKey,
      "user-alice", "user-bob", coupleId, aliceFingerprint
    ),
    /impressão digital da chave pública não confere/
  );

  const otherCoupleKey = await ecdh.deriveCoupleKey(
    alicePrivate, aliceStored.publicKey, bobStored.publicKey,
    "user-alice", "user-bob", "couple-test-002", bobFingerprint
  );
  await assert.rejects(
    cryptoEngine.decryptText(otherCoupleKey, encrypted, "couple-record:" + coupleId),
    /Falha na autenticação/
  );

  await assert.rejects(
    ecdh.unlockIdentityPrivateKey(bobDataKey, aliceStored, "user-alice"),
    /Falha na autenticação/
  );
  await assert.rejects(
    ecdh.unlockIdentityPrivateKey(aliceDataKey, aliceStored, "user-other"),
    /inválida ou pertencente a outra conta/
  );
});

test("ECDH: rejeita participantes iguais e chave pública inválida", async () => {
  const dataKey = await cryptoEngine.generateDataKey();
  const stored = await ecdh.createIdentityKeyPair("user-one", dataKey);
  const privateKey = await ecdh.unlockIdentityPrivateKey(dataKey, stored, "user-one");

  await assert.rejects(
    ecdh.deriveCoupleKey(
      privateKey, stored.publicKey, stored.publicKey,
      "user-one", "user-one", "couple-test"
    ),
    /duas contas diferentes/
  );
  await assert.rejects(
    ecdh.deriveCoupleKey(
      privateKey, stored.publicKey, { kty: "EC", crv: "P-384", x: "x", y: "y" },
      "user-one", "user-two", "couple-test"
    ),
    /Chave pública ECDH inválida/
  );
});

test("ECDH: identidade privada pode ficar apenas no armazenamento local criptografado", async () => {
  const records = new Map();
  let unlocked = true;
  globalThis.CCSecureStorage = {
    isUnlocked: () => unlocked,
    get: async id => records.has(id) ? structuredClone(records.get(id)) : null,
    put: async (id, value) => { records.set(id, structuredClone(value)); }
  };

  const created = await ecdh.createIdentityKeyPairInSecureStorage("user-local");
  assert.match(created.fingerprint, /^[A-F0-9]{64}$/);
  assert.equal(Object.hasOwn(created.publicKey, "d"), false);
  assert.equal(JSON.stringify(created).includes('"privateKey"'), false);
  assert.equal(records.size, 1);

  const privateKey = await ecdh.unlockIdentityPrivateKeyFromSecureStorage("user-local");
  assert.equal(privateKey.type, "private");
  await assert.rejects(
    ecdh.createIdentityKeyPairInSecureStorage("user-local"),
    /já possui uma identidade criptográfica/
  );

  unlocked = false;
  await assert.rejects(
    ecdh.unlockIdentityPrivateKeyFromSecureStorage("user-local"),
    /Desbloqueie o cofre pessoal/
  );
  delete globalThis.CCSecureStorage;
});
