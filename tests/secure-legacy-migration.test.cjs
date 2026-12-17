const test = require("node:test");
const assert = require("node:assert/strict");

const coupleId = "11111111-1111-4111-8111-111111111111";
const userId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const rows = [
  {
    id: "22222222-2222-4222-8222-222222222222",
    couple_id: coupleId,
    record_type: "note",
    record_key: "legacy-note-1",
    data: { from: "ela", txt: "texto privado" },
    revision: 3,
    deleted_at: null
  },
  {
    id: "33333333-3333-4333-8333-333333333333",
    couple_id: coupleId,
    record_type: "note",
    record_key: "opaque-existing",
    data: { version: 1, algorithm: "AES-GCM-256", epoch: 1, iv: "AAAAAAAAAAAAAAAA", ciphertext: "AAAAAAAAAAAAAAAAAAAAAA" },
    revision: 4,
    deleted_at: null
  }
];

globalThis.CCSecureVault = { isUnlocked: () => true };
globalThis.CCSecureStorage = { isUnlocked: () => true };
globalThis.CCSecureEpochVault = { async load() { return { type: "secret" }; } };
globalThis.CCSecureSync = {
  async sealRecords(couple, epoch, records) {
    assert.equal(couple, coupleId);
    assert.equal(epoch, 1);
    assert.equal(records.length, 1);
    return [{
      record_type: records[0].record_type,
      record_key: "44444444-4444-4444-8444-444444444444",
      data: { version: 1, algorithm: "AES-GCM-256", epoch: 1, iv: "AAAAAAAAAAAAAAAA", ciphertext: "BBBBBBBBBBBBBBBBBBBBBB" }
    }];
  }
};
require("../js/services/secure-legacy-migration.js");
const migration = globalThis.CCSecureLegacyMigration;

function clientMock({ membership = true, sourceRows = rows, rpcResult = 4 } = {}) {
  const calls = [];
  const client = {
    auth: { async getUser() { return { data: { user: { id: userId } }, error: null }; } },
    from(table) {
      assert.ok(["couple_members", "couple_records"].includes(table));
      const query = {
        select() { return query; },
        eq() { return query; },
        is() { return query; },
        order() { return query; },
        limit() { return query; },
        gt() { return query; },
        async maybeSingle() { return { data: membership ? { couple_id: coupleId, user_id: userId } : null, error: null }; },
        then(resolve, reject) { return Promise.resolve({ data: sourceRows, error: null }).then(resolve, reject); }
      };
      return query;
    },
    async rpc(name, args) {
      calls.push({ name, args });
      return { data: rpcResult, error: null };
    }
  };
  return { client, calls };
}

test("migração legada: preview apenas identifica registros sem alterar o servidor", async () => {
  const { client, calls } = clientMock();
  const result = await migration.preview(client, coupleId, 1);
  assert.equal(result.scanned, 2);
  assert.equal(result.legacy, 1);
  assert.equal(result.encrypted, 1);
  assert.equal(calls.length, 0);
});

test("migração legada: envia somente envelope cifrado e revisão esperada à RPC", async () => {
  const { client, calls } = clientMock();
  const result = await migration.migrateBatch(client, coupleId, 1, { maxRecords: 1 });
  assert.equal(result.migrated, 1);
  assert.equal(calls.length, 1);
  assert.equal(calls[0].name, "migrate_legacy_couple_record");
  assert.equal(calls[0].args.p_record_id, rows[0].id);
  assert.equal(calls[0].args.p_expected_revision, 3);
  assert.equal(calls[0].args.p_new_record_key, "44444444-4444-4444-8444-444444444444");
  assert.equal(calls[0].args.p_encrypted_data.ciphertext, "BBBBBBBBBBBBBBBBBBBBBB");
  assert.equal(JSON.stringify(calls[0].args).includes("texto privado"), false);
});

test("migração legada: bloqueia sem vínculo ativo", async () => {
  const { client, calls } = clientMock({ membership: false });
  await assert.rejects(migration.migrateBatch(client, coupleId, 1), /vínculo ativo/);
  assert.equal(calls.length, 0);
});

test("migração legada: interrompe se o servidor não confirma a revisão seguinte", async () => {
  const { client } = clientMock({ rpcResult: 99 });
  await assert.rejects(migration.migrateBatch(client, coupleId, 1, { maxRecords: 1 }), /não confirmou a nova revisão/);
});
