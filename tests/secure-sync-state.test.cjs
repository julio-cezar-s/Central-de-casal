const test = require("node:test");
const assert = require("node:assert/strict");

const items = new Map();
globalThis.CCSecureStorage = {
  isUnlocked: () => true,
  async get(id) { return items.has(id) ? structuredClone(items.get(id)) : null; },
  async put(id, value) { items.set(id, structuredClone(value)); }
};
require("../js/services/secure-sync-state.js");

const state = globalThis.CCSecureSyncState;
const userA = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const userB = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";
const coupleA = "11111111-1111-4111-8111-111111111111";
const coupleB = "22222222-2222-4222-8222-222222222222";

test("estado seguro: isola dados por usuário e casal", async () => {
  await state.write(userA, coupleA, "outbox", { pending: ["secret"] });
  assert.deepEqual(await state.read(userA, coupleA, "outbox"), { pending: ["secret"] });
  assert.deepEqual(await state.read(userB, coupleA, "outbox"), {});
  assert.deepEqual(await state.read(userA, coupleB, "outbox"), {});
  assert.equal(items.size, 1);
});

test("estado seguro: atualizações concorrentes são serializadas sem perder incrementos", async () => {
  await Promise.all(Array.from({ length: 25 }, () =>
    state.update(userA, coupleA, "revisions", value => ({
      count: (value.count || 0) + 1
    }))
  ));
  assert.deepEqual(await state.read(userA, coupleA, "revisions"), { count: 25 });
});

test("estado seguro: recusa nomes, identidades e envelopes corrompidos", async () => {
  await assert.rejects(state.read(userA, coupleA, "plaintext"), /não permitido/);
  await assert.rejects(state.write("not-a-uuid", coupleA, "keys", {}), /Identificador do usuário inválido/);
  await assert.rejects(state.write(userA, coupleA, "keys", null), /precisa ser um objeto JSON/);
  await assert.rejects(state.update(userA, coupleA, "keys", null), /função/);

  const key = "secure-sync-state:v1:" + userA + ":" + coupleA + ":snapshot";
  items.set(key, { version: 1, userId: userA, coupleId: coupleA, name: "outbox", value: {} });
  await assert.rejects(state.read(userA, coupleA, "snapshot"), /inválido ou corrompido/);
});


test("estado seguro: importa fila legada já migrada sem apagar a cópia original", async () => {
  const legacyId = "cc-sync-outbox-v1:linked:" + userB + ":" + coupleB;
  const legacyValue = { "note:remote-1": { record_type: "note", record_key: "remote-1", data: { txt: "pendente" } } };
  items.set(legacyId, structuredClone(legacyValue));

  const result = await state.migrateLegacy(userB, coupleB);
  assert.ok(result.migrated.includes("outbox"));
  assert.deepEqual(await state.read(userB, coupleB, "outbox"), legacyValue);
  assert.deepEqual(items.get(legacyId), legacyValue);
});

test("estado seguro: não sobrescreve cópias divergentes durante migração", async () => {
  const legacyId = "cc-sync-keys-v1:linked:" + userB + ":" + coupleB;
  items.set(legacyId, { old: "value" });
  await state.write(userB, coupleB, "keys", { new: "value" });
  await assert.rejects(state.migrateLegacy(userB, coupleB), /divergem/);
  assert.deepEqual(items.get(legacyId), { old: "value" });
  assert.deepEqual(await state.read(userB, coupleB, "keys"), { new: "value" });
});
