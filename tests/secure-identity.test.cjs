const test = require("node:test");
const assert = require("node:assert/strict");
const { webcrypto } = require("node:crypto");

globalThis.crypto = webcrypto;
globalThis.CryptoKey = webcrypto.CryptoKey;
require("../js/services/crypto.js");
require("../js/services/ecdh.js");
require("../js/services/secure-identity.js");

const records = new Map();
let unlocked = true;
globalThis.CCSecureStorage = {
  isUnlocked: () => unlocked,
  get: async id => records.has(id) ? structuredClone(records.get(id)) : null,
  put: async (id, value) => { records.set(id, structuredClone(value)); }
};

function mockSupabase() {
  const memberships = [
    { couple_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", user_id: "11111111-1111-4111-8111-111111111111", revoked_at: null },
    { couple_id: "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", user_id: "22222222-2222-4222-8222-222222222222", revoked_at: null }
  ];
  const publicKeys = [];
  return {
    publicKeys,
    from(table) {
      const filters = {};
      let inserted = null;
      const query = {
        select() { return query; },
        eq(key, value) { filters[key] = value; return query; },
        is(key, value) { filters[key] = value; return query; },
        neq(key, value) { filters[key] = { neq: value }; return query; },
        limit() { return query; },
        async maybeSingle() {
          const rows = table === "couple_members" ? memberships : publicKeys;
          const found = rows.filter(row => Object.entries(filters).every(([key, value]) =>
            value && typeof value === "object" && "neq" in value
              ? row[key] !== value.neq
              : row[key] === value
          ));
          return { data: found[0] || null, error: null };
        },
        async insert(value) {
          if (publicKeys.some(row => row.couple_id === value.couple_id && row.user_id === value.user_id)) {
            return { error: { code: "23505", message: "duplicate" } };
          }
          publicKeys.push(structuredClone(value));
          return { error: null };
        },
        then(resolve, reject) {
          const rows = table === "couple_members" ? memberships : publicKeys;
          const found = rows.filter(row => Object.entries(filters).every(([key, value]) =>
            value && typeof value === "object" && "neq" in value
              ? row[key] !== value.neq
              : row[key] === value
          ));
          return Promise.resolve({ data: found, error: null }).then(resolve, reject);
        }
      };
      return query;
    }
  };
}

const coupleId = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const aliceId = "11111111-1111-4111-8111-111111111111";
const bobId = "22222222-2222-4222-8222-222222222222";

test("publica apenas a chave pública e é idempotente para o mesmo aparelho", async () => {
  records.clear();
  const client = mockSupabase();
  const first = await globalThis.CCSecureIdentity.registerCurrentDevice(client, coupleId, aliceId);
  assert.equal(first.registered, true);
  assert.equal(first.alreadyRegistered, false);
  assert.equal(client.publicKeys.length, 1);
  assert.equal(Object.hasOwn(client.publicKeys[0].public_key, "d"), false);

  const second = await globalThis.CCSecureIdentity.registerCurrentDevice(client, coupleId, aliceId);
  assert.equal(second.alreadyRegistered, true);
  assert.equal(client.publicKeys.length, 1);
  assert.match(first.fingerprint, /^[A-F0-9]{64}$/);
});

test("recupera a chave pública do parceiro e exige impressão digital confirmada", async () => {
  records.clear();
  const client = mockSupabase();
  const alice = await globalThis.CCEcdh.createIdentityKeyPairInSecureStorage(aliceId);
  const bob = await globalThis.CCEcdh.createIdentityKeyPairInSecureStorage(bobId);
  client.publicKeys.push({
    couple_id: coupleId, user_id: aliceId, key_version: 1, curve: "P-256",
    public_key: alice.publicKey, fingerprint: alice.fingerprint
  }, {
    couple_id: coupleId, user_id: bobId, key_version: 1, curve: "P-256",
    public_key: bob.publicKey, fingerprint: bob.fingerprint
  });

  const partner = await globalThis.CCSecureIdentity.getPartnerPublicKey(client, coupleId, aliceId);
  assert.equal(partner.userId, bobId);
  await assert.rejects(
    globalThis.CCSecureIdentity.deriveConfirmedCoupleKey(client, coupleId, aliceId, "0".repeat(64)),
    /conferida com a outra pessoa/
  );
  const shared = await globalThis.CCSecureIdentity.deriveConfirmedCoupleKey(client, coupleId, aliceId, bob.fingerprint);
  assert.equal(shared.algorithm.name, "AES-GCM");
});
