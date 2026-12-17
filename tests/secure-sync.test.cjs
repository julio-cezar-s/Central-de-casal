const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;

require("../js/services/crypto.js");
require("../js/services/secure-records.js");

const coupleId = "11111111-1111-4111-8111-111111111111";
const epoch = 4;
const epochKey = globalThis.CCCrypto.generateDataKey().then(raw => globalThis.CCCrypto.importDataKey(raw));
const secureItems = new Map();

globalThis.CCSecureStorage = {
  isUnlocked: () => true,
  async get(id) { return secureItems.has(id) ? structuredClone(secureItems.get(id)) : null; },
  async put(id, value) { secureItems.set(id, structuredClone(value)); }
};
globalThis.CCSecureEpochVault = {
  async load(requestedCouple, requestedEpoch) {
    if (requestedCouple !== coupleId || requestedEpoch !== epoch) return null;
    return epochKey;
  }
};
require("../js/services/secure-sync.js");

const sync = globalThis.CCSecureSync;

test("adaptador de sincronização: cifra registros e mantém ID remoto estável", async () => {
  const local = [{
    record_type: "note",
    record_key: "note:local-123",
    data: { from: "ela", txt: "mensagem privada", date: "2026-12-17", seen: false }
  }];
  const first = await sync.sealRecords(coupleId, epoch, local);
  const second = await sync.sealRecords(coupleId, epoch, local.map(x => ({
    ...x, data: { ...x.data, txt: "mensagem editada" }
  })));

  assert.equal(first.length, 1);
  assert.match(first[0].record_key, /^[0-9a-f-]{36}$/);
  assert.equal(first[0].record_key, second[0].record_key);
  assert.equal(first[0].record_type, "note");
  assert.equal(JSON.stringify(first[0]).includes("mensagem privada"), false);
  assert.equal(JSON.stringify(first[0]).includes("2026-12-17"), false);
  assert.equal(secureItems.size, 1);
});

test("adaptador de sincronização: abre linha remota e reconstrói dados locais", async () => {
  const local = [{
    record_type: "wellbeing",
    record_key: "local-wellbeing-9",
    data: { sint: ["ansiedade"], lvl: 2, note: "somente no aparelho", date: "2026-12-17" }
  }];
  const [sealed] = await sync.sealRecords(coupleId, epoch, local);
  const [opened] = await sync.openRows(coupleId, [{
    ...sealed, revision: 3, deleted_at: null, updated_at: "2026-12-17T16:00:00Z"
  }]);

  assert.equal(opened.record_type, "wellbeing");
  assert.equal(opened.record_key, local[0].record_key);
  assert.deepEqual(opened.data, local[0].data);
  assert.equal(opened.revision, 3);
});

test("adaptador de sincronização: recusa categoria adulterada, chave ausente e lista duplicada", async () => {
  const local = [{
    record_type: "mood",
    record_key: "cc1:mood:all:2026-12-17",
    data: { date: "2026-12-17", value: 4 }
  }];
  const [sealed] = await sync.sealRecords(coupleId, epoch, local);

  await assert.rejects(sync.openRows(coupleId, [{
    ...sealed, record_type: "alert"
  }]), /Falha na autenticação/);
  await assert.rejects(sync.openRows(coupleId, [{
    ...sealed, data: { ...sealed.data, epoch: 5 }
  }]), /chave da época 5 não está disponível/);
  await assert.rejects(sync.sealRecords(coupleId, epoch, [local[0], local[0]]), /mais de uma vez/);
  await assert.rejects(sync.sealRecords(coupleId, epoch, [{
    record_type: "unknown", record_key: "x", data: {}
  }]), /categoria ou identificador/);
});

test("adaptador de sincronização: libido mantém somente papel público e autentica alteração", async () => {
  const local = [{
    record_type: "libido",
    record_key: "lib:ela:2026-12-17",
    data: { date: "2026-12-17", role: "ela", value: 5 }
  }];
  const [sealed] = await sync.sealRecords(coupleId, epoch, local);
  assert.equal(sealed.data.role, "ela");
  assert.equal(sealed.data.date, undefined);
  assert.equal(sealed.data.value, undefined);
  await assert.rejects(sync.openRows(coupleId, [{
    ...sealed, data: { ...sealed.data, role: "ele" }
  }]), /Falha na autenticação|não corresponde aos metadados/);
});


test("adaptador de sincronização: valida campos obrigatórios antes e depois da criptografia", async () => {
  await assert.rejects(sync.sealRecords(coupleId, epoch, [{
    record_type: "note", record_key: "note-without-text", data: { from: "ela" }
  }]), /Texto do recado obrigatório/);

  const key = await epochKey;
  const malformed = await globalThis.CCSecureRecords.sealRecord(
    key, coupleId, epoch, { record_type: "idea", c: "fil" }
  );
  await assert.rejects(sync.openRows(coupleId, [malformed]), /Título da ideia obrigatório/);

  await assert.rejects(sync.sealRecords(coupleId, epoch, [{
    record_type: "mood", record_key: "invalid-date", data: { date: "2026-02-30", value: 3 }
  }]), /Data inválida/);
});


test("adaptador de sincronização: aparelho parceiro memoriza a chave remota como identidade estável", async () => {
  const local = [{
    record_type: "mood",
    record_key: "cc1:mood:all:2026-12-17",
    data: { date: "2026-12-17", value: 4 }
  }];
  const [sealed] = await sync.sealRecords(coupleId, epoch, local);
  secureItems.delete("secure-sync-record-map:v1:" + coupleId);
  const [opened] = await sync.openRows(coupleId, [{
    ...sealed, revision: 1, deleted_at: null, updated_at: "2026-12-17T16:00:00Z"
  }]);
  assert.equal(opened.record_key, sealed.record_key);

  const [updated] = await sync.sealRecords(coupleId, epoch, [{
    ...opened, data: { ...opened.data, value: 5 }
  }]);
  assert.equal(updated.record_key, sealed.record_key);
  assert.notEqual(updated.data.ciphertext, sealed.data.ciphertext);
});


test("adaptador de sincronização: constrói somente a allowlist e mantém dados privados fora", () => {
  const state = {
    role: "ele",
    alerts: [{ _ccSyncId: "alert-local-1", sint: ["dor"], lvl: 1, note: "alerta", privateField: "não enviar" }],
    me: [{ _ccSyncId: "wellbeing-local-1", sint: ["cansaço"], mot: ["trabalho"], need: ["apoio"], lvl: 2, note: "bem-estar" }],
    rec: [{ _ccSyncId: "note-local-1", from: "ele", txt: "recado", date: "2026-12-17" }],
    ideas: [{ _ccSyncId: "idea-local-1", c: "fil", ti: "passeio", note: "fim de semana", who: "ambos", done: false }],
    ck: { "2026-12-17": 4 },
    hist: ["2026-12-01"],
    lib: { "2026-12-17": { ele: 3, ela: 5 } },
    ev: [{ secret: "não sincronizar" }],
    int: [{ secret: "não sincronizar" }],
    ag: [{ secret: "não sincronizar" }],
    dt: [{ secret: "não sincronizar" }],
    pin: "1234"
  };
  const withoutConsent = sync.buildLocalRecords(state, {
    phase: "linked", personRole: "ele", libidoShareEnabled: false
  });
  assert.deepEqual(withoutConsent.map(row => row.record_type), [
    "alert", "wellbeing", "note", "idea", "mood", "cycle_history"
  ]);
  assert.equal(JSON.stringify(withoutConsent).includes("não enviar"), false);
  assert.equal(JSON.stringify(withoutConsent).includes("não sincronizar"), false);
  assert.equal(JSON.stringify(withoutConsent).includes("1234"), false);

  const withConsent = sync.buildLocalRecords(state, {
    phase: "linked", personRole: "ele", libidoShareEnabled: true
  });
  const libido = withConsent.filter(row => row.record_type === "libido");
  assert.equal(libido.length, 1);
  assert.deepEqual(libido[0].data, { date: "2026-12-17", role: "ele", value: 3 });
});

test("adaptador de sincronização: IDs locais de registros em lista permanecem estáveis", () => {
  const state = { alerts: [{ sint: ["dor"], lvl: 1, note: "alerta" }] };
  const first = sync.buildLocalRecords(state, null);
  const second = sync.buildLocalRecords(state, null);
  assert.equal(first[0].record_key, second[0].record_key);
  assert.ok(state.alerts[0]._ccSyncId);
});
