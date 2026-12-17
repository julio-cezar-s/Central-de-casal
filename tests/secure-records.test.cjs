const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/ecdh.js");
require("../js/services/secure-records.js");

const records = globalThis.CCSecureRecords;
const coupleId = "11111111-1111-4111-8111-111111111111";
const otherCoupleId = "22222222-2222-4222-8222-222222222222";

test("registros compartilhados: cifra campos e mantém apenas a categoria necessária à validação do servidor", async () => {
  const epoch = await records.createEpochKey();
  const privateRecord = {
    record_type: "wellbeing",
    date: "2026-12-16",
    note: "conteúdo privado que não pode aparecer no servidor",
    role: "ela"
  };
  const sealed = await records.sealRecord(epoch.key, coupleId, 3, privateRecord);

  assert.equal(sealed.record_type, "wellbeing");
  assert.match(sealed.record_key, /^[0-9a-f-]{36}$/);
  assert.equal(sealed.data.epoch, 3);
  assert.equal(JSON.stringify(sealed).includes("wellbeing"), true);
  assert.equal(JSON.stringify(sealed).includes("conteúdo privado"), false);
  assert.equal(JSON.stringify(sealed).includes("2026-12-16"), false);
  assert.deepEqual((await records.openRecord(epoch.key, coupleId, sealed)).record, privateRecord);
});

test("registros compartilhados: casal, identificador e época são autenticados", async () => {
  const epoch = await records.createEpochKey();
  const sealed = await records.sealRecord(epoch.key, coupleId, 4, { record_type: "mood", value: "segredo" });

  await assert.rejects(records.openRecord(epoch.key, otherCoupleId, sealed), /Falha na autenticação/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    ...sealed, record_key: "33333333-3333-4333-8333-333333333333"
  }), /Falha na autenticação/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    ...sealed, data: { ...sealed.data, epoch: 5 }
  }), /Falha na autenticação/);

  const changed = {
    ...sealed,
    data: {
      ...sealed.data,
      ciphertext: (sealed.data.ciphertext[0] === "A" ? "B" : "A") + sealed.data.ciphertext.slice(1)
    }
  };
  await assert.rejects(records.openRecord(epoch.key, coupleId, changed), /Falha na autenticação/);
});

test("registros compartilhados: rejeita envelope e identificadores inválidos", async () => {
  const epoch = await records.createEpochKey();
  await assert.rejects(records.sealRecord(epoch.key, "casal-invalido", 1, { record_type: "mood", ok: true }), /Identificador do casal inválido/);
  await assert.rejects(records.sealRecord(epoch.key, coupleId, 0, { record_type: "mood", ok: true }), /Época criptográfica inválida/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    record_type: "unsupported", record_key: "not-a-uuid", data: {}
  }), /Tipo remoto/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    ...await records.sealRecord(epoch.key, coupleId, 1, { record_type: "mood", ok: true }),
    data: { version: 1, algorithm: "AES-GCM-256", epoch: 1, iv: "bad", ciphertext: "bad", extra: true }
  }), /Envelope remoto inválido/);
});

test("chave de época: envelope ECDH só abre para destinatário e casal corretos", async () => {
  const aliceId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
  const bobId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
  const alicePersonalKey = await globalThis.CCCrypto.generateDataKey();
  const bobPersonalKey = await globalThis.CCCrypto.generateDataKey();
  const [aliceStored, bobStored] = await Promise.all([
    globalThis.CCEcdh.createIdentityKeyPair(aliceId, alicePersonalKey),
    globalThis.CCEcdh.createIdentityKeyPair(bobId, bobPersonalKey)
  ]);
  const [alicePrivate, bobPrivate] = await Promise.all([
    globalThis.CCEcdh.unlockIdentityPrivateKey(alicePersonalKey, aliceStored, aliceId),
    globalThis.CCEcdh.unlockIdentityPrivateKey(bobPersonalKey, bobStored, bobId)
  ]);
  const [aliceFingerprint, bobFingerprint] = await Promise.all([
    globalThis.CCEcdh.getPublicKeyFingerprint(aliceStored.publicKey, aliceId),
    globalThis.CCEcdh.getPublicKeyFingerprint(bobStored.publicKey, bobId)
  ]);
  const [aliceWrappingKey, bobWrappingKey] = await Promise.all([
    globalThis.CCEcdh.deriveCoupleKey(alicePrivate, aliceStored.publicKey, bobStored.publicKey, aliceId, bobId, coupleId, bobFingerprint),
    globalThis.CCEcdh.deriveCoupleKey(bobPrivate, bobStored.publicKey, aliceStored.publicKey, bobId, aliceId, coupleId, aliceFingerprint)
  ]);
  const epoch = await records.createEpochKey();
  const envelope = await records.wrapEpochKey(aliceWrappingKey, epoch.rawKey, coupleId, 8, aliceId, bobId);
  const recovered = await records.unwrapEpochKey(bobWrappingKey, envelope, coupleId, 8, bobId, aliceId);
  assert.deepEqual(recovered.rawKey, epoch.rawKey);

  await assert.rejects(
    records.unwrapEpochKey(bobWrappingKey, envelope, otherCoupleId, 8, bobId, aliceId),
    /Falha na autenticação/
  );
  await assert.rejects(
    records.unwrapEpochKey(bobWrappingKey, envelope, coupleId, 8, aliceId, bobId),
    /destinado a outra identidade/
  );
  await assert.rejects(
    records.unwrapEpochKey(bobWrappingKey, envelope, coupleId, 9, bobId, aliceId),
    /destinado a outra identidade/
  );
});


test("libido criptografada: publica somente o papel necessário ao consentimento", async () => {
  const epoch = await records.createEpochKey();
  const privateRecord = { record_type: "libido", date: "2026-12-17", role: "ela", value: 4 };
  const sealed = await records.sealRecord(epoch.key, coupleId, 9, privateRecord);

  assert.equal(sealed.record_type, "libido");
  assert.equal(sealed.data.role, "ela");
  assert.equal(sealed.data.date, undefined);
  assert.equal(sealed.data.value, undefined);
  assert.equal(JSON.stringify(sealed).includes("2026-12-17"), false);
  assert.deepEqual((await records.openRecord(epoch.key, coupleId, sealed)).record, privateRecord);

  await assert.rejects(records.sealRecord(epoch.key, coupleId, 9, {
    ...privateRecord, role: "unknown"
  }), /identificar o participante/);

  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    ...sealed, data: { ...sealed.data, role: "ele" }
  }), /Falha na autenticação|não corresponde aos metadados/);
});
