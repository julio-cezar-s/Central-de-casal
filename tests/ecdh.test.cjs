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

  const coupleId = "couple-test-001";
  const [aliceCoupleKey, bobCoupleKey] = await Promise.all([
    ecdh.deriveCoupleKey(
      alicePrivate, aliceStored.publicKey, bobStored.publicKey,
      "user-alice", "user-bob", coupleId
    ),
    ecdh.deriveCoupleKey(
      bobPrivate, bobStored.publicKey, aliceStored.publicKey,
      "user-bob", "user-alice", coupleId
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

  const otherCoupleKey = await ecdh.deriveCoupleKey(
    alicePrivate, aliceStored.publicKey, bobStored.publicKey,
    "user-alice", "user-bob", "couple-test-002"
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
