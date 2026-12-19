const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
const path = require("node:path");
const { webcrypto } = require("node:crypto");

function loadCryptoServices() {
  const sandbox = {
    crypto: webcrypto,
    TextEncoder,
    TextDecoder,
    Uint8Array,
    ArrayBuffer,
    btoa: value => Buffer.from(value, "binary").toString("base64"),
    atob: value => Buffer.from(value, "base64").toString("binary")
  };
  vm.createContext(sandbox);
  for (const file of ["crypto.js", "ecdh.js", "shared-crypto.js"]) {
    const source = fs.readFileSync(path.join(__dirname, "../../js/services", file), "utf8");
    vm.runInContext(source, sandbox, { filename: file });
  }
  return sandbox;
}

const USER_A = "11111111-1111-4111-8111-111111111111";
const USER_B = "22222222-2222-4222-8222-222222222222";
const COUPLE = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";

async function createIdentities(api) {
  const keyA = await api.CCCrypto.generateDataKey();
  const keyB = await api.CCCrypto.generateDataKey();
  const identityA = await api.CCEcdh.createIdentityKeyPair(USER_A, keyA);
  const identityB = await api.CCEcdh.createIdentityKeyPair(USER_B, keyB);
  const privateA = await api.CCEcdh.unlockIdentityPrivateKey(keyA, identityA, USER_A);
  const privateB = await api.CCEcdh.unlockIdentityPrivateKey(keyB, identityB, USER_B);
  const fingerprintA = await api.CCEcdh.getPublicKeyFingerprint(identityA.publicKey, USER_A);
  const fingerprintB = await api.CCEcdh.getPublicKeyFingerprint(identityB.publicKey, USER_B);
  return { keyA, keyB, identityA, identityB, privateA, privateB, fingerprintA, fingerprintB };
}

test("ECDH + HKDF gera a mesma chave nos dois participantes", async () => {
  const api = loadCryptoServices();
  const ids = await createIdentities(api);
  const sharedA = await api.CCEcdh.deriveCoupleKey(
    ids.privateA, ids.identityA.publicKey, ids.identityB.publicKey,
    USER_A, USER_B, COUPLE, ids.fingerprintB
  );
  const sharedB = await api.CCEcdh.deriveCoupleKey(
    ids.privateB, ids.identityB.publicKey, ids.identityA.publicKey,
    USER_B, USER_A, COUPLE, ids.fingerprintA
  );
  const encrypted = await api.CCCrypto.encryptText(sharedA, "segredo de teste", "e2e-test:v1");
  assert.equal(await api.CCCrypto.decryptText(sharedB, encrypted, "e2e-test:v1"), "segredo de teste");
});

test("ECDH rejeita chave pública própria que não corresponde à chave privada", async () => {
  const api = loadCryptoServices();
  const ids = await createIdentities(api);
  await assert.rejects(
    api.CCEcdh.deriveCoupleKey(
      ids.privateA, ids.identityB.publicKey, ids.identityB.publicKey,
      USER_A, USER_B, COUPLE, ids.fingerprintB
    ),
    /chave privada.*chave pública|par de chaves/i
  );
});

test("ECDH rejeita fingerprint do parceiro adulterada", async () => {
  const api = loadCryptoServices();
  const ids = await createIdentities(api);
  await assert.rejects(
    api.CCEcdh.deriveCoupleKey(
      ids.privateA, ids.identityA.publicKey, ids.identityB.publicKey,
      USER_A, USER_B, COUPLE, "0".repeat(64)
    ),
    /impressão digital/i
  );
});

test("AES-GCM rejeita contexto e ciphertext adulterados", async () => {
  const api = loadCryptoServices();
  const key = await api.CCCrypto.generateDataKey();
  const envelope = await api.CCCrypto.encryptText(key, "conteúdo privado", "couple:record:1");
  await assert.rejects(
    api.CCCrypto.decryptText(key, envelope, "couple:record:2"),
    /autenticação dos dados/i
  );
  const changed = { ...envelope, ciphertext: envelope.ciphertext.slice(0, -1) + (envelope.ciphertext.endsWith("A") ? "B" : "A") };
  await assert.rejects(
    api.CCCrypto.decryptText(key, changed, "couple:record:1"),
    /autenticação dos dados/i
  );
});

test("dados compartilhados ficam vinculados ao casal, registro, época e finalidade", async () => {
  const api = loadCryptoServices();
  const key = await api.CCCrypto.generateDataKey();
  const recordId = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
  const record = { record_type: "note", text: "anotação privada" };
  const envelope = await api.CCSharedCrypto.encryptRecord(key, COUPLE, recordId, 7, record);

  assert.equal(
    JSON.stringify(await api.CCSharedCrypto.decryptRecord(key, COUPLE, recordId, 7, envelope)),
    JSON.stringify(record)
  );
  await assert.rejects(
    api.CCSharedCrypto.decryptRecord(key, "cccccccc-cccc-4ccc-8ccc-cccccccccccc", recordId, 7, envelope),
    /autenticação dos dados/i
  );
  await assert.rejects(
    api.CCSharedCrypto.decryptRecord(key, COUPLE, "dddddddd-dddd-4ddd-8ddd-dddddddddddd", 7, envelope),
    /autenticação dos dados/i
  );
  await assert.rejects(
    api.CCSharedCrypto.decryptRecord(key, COUPLE, recordId, 8, envelope),
    /outra época/i
  );

  const quizEnvelope = await api.CCSharedCrypto.encryptQuiz(key, COUPLE, recordId, 7, { title: "Quiz privado" });
  await assert.rejects(
    api.CCSharedCrypto.decryptRecord(key, COUPLE, recordId, 7, quizEnvelope),
    /autenticação dos dados/i
  );
});

test("envelopes de chave usam PBKDF2-SHA256 e rejeitam senha incorreta", async () => {
  const api = loadCryptoServices();
  const rawKey = await api.CCCrypto.generateDataKey();
  const envelope = await api.CCCrypto.createKeyEnvelope("senha-mestra-de-teste", rawKey);
  const restored = await api.CCCrypto.openKeyEnvelope("senha-mestra-de-teste", envelope);

  assert.equal(Buffer.from(restored).toString("hex"), Buffer.from(rawKey).toString("hex"));
  await assert.rejects(
    api.CCCrypto.openKeyEnvelope("senha-incorreta-de-teste", envelope),
    /não foi possível desbloquear a chave/i
  );
  await assert.rejects(
    api.CCCrypto.openKeyEnvelope("senha-mestra-de-teste", { ...envelope, iterations: 1 }),
    /parâmetro de derivação/i
  );
  rawKey.fill(0);
  restored.fill(0);
});

test("cada operação AES-GCM gera um IV aleatório distinto", async () => {
  const api = loadCryptoServices();
  const key = await api.CCCrypto.generateDataKey();
  const envelopes = await Promise.all(
    Array.from({ length: 32 }, () => api.CCCrypto.encryptText(key, "mesmo conteúdo", "iv-uniqueness:v1"))
  );
  const ivs = envelopes.map(item => item.iv);
  assert.equal(new Set(ivs).size, ivs.length);
});
