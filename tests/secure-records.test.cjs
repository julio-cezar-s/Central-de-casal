const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/secure-records.js");

const records = globalThis.CCSecureRecords;
const coupleId = "11111111-1111-4111-8111-111111111111";
const otherCoupleId = "22222222-2222-4222-8222-222222222222";

test("registros compartilhados: cifra conteúdo e oculta tipo e campos", async () => {
  const epoch = await records.createEpochKey();
  const privateRecord = {
    record_type: "wellbeing",
    date: "2026-12-16",
    note: "conteúdo privado que não pode aparecer no servidor",
    role: "ela"
  };
  const sealed = await records.sealRecord(epoch.key, coupleId, 3, privateRecord);

  assert.equal(sealed.record_type, "sealed");
  assert.match(sealed.record_key, /^[0-9a-f-]{36}$/);
  assert.equal(sealed.data.epoch, 3);
  assert.equal(JSON.stringify(sealed).includes("wellbeing"), false);
  assert.equal(JSON.stringify(sealed).includes("conteúdo privado"), false);
  assert.equal(JSON.stringify(sealed).includes("2026-12-16"), false);
  assert.deepEqual((await records.openRecord(epoch.key, coupleId, sealed)).record, privateRecord);
});

test("registros compartilhados: casal, identificador e época são autenticados", async () => {
  const epoch = await records.createEpochKey();
  const sealed = await records.sealRecord(epoch.key, coupleId, 4, { value: "segredo" });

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
  await assert.rejects(records.sealRecord(epoch.key, "casal-invalido", 1, { ok: true }), /Identificador do casal inválido/);
  await assert.rejects(records.sealRecord(epoch.key, coupleId, 0, { ok: true }), /Época criptográfica inválida/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    record_type: "alert", record_key: "not-a-uuid", data: {}
  }), /Tipo remoto/);
  await assert.rejects(records.openRecord(epoch.key, coupleId, {
    ...await records.sealRecord(epoch.key, coupleId, 1, { ok: true }),
    data: { version: 1, algorithm: "AES-GCM-256", epoch: 1, iv: "bad", ciphertext: "bad", extra: true }
  }), /Envelope remoto inválido/);
});
