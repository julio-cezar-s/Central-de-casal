const test = require("node:test");
const assert = require("node:assert/strict");
require("../js/services/secure-cloud-vault.js");

const userId = "11111111-1111-4111-8111-111111111111";
const coupleId = "22222222-2222-4222-8222-222222222222";
const fingerprint = "A".repeat(64);
let vault;
let localIdentity;
let remoteRows;
let anonymous;

function setup() {
  vault = { version: 1, passwordEnvelope: { version: 1 }, recoveryEnvelope: { version: 1 } };
  localIdentity = {
    version: 1, curve: "P-256", userId, privateKey: { kty: "EC", crv: "P-256", d: "private" },
    publicKey: { kty: "EC", crv: "P-256", x: "x", y: "y" }, fingerprint
  };
  remoteRows = [];
  anonymous = false;
  globalThis.CCSecureVault = { isUnlocked: () => true, exportForCloud: () => structuredClone(vault) };
  globalThis.CCSecureStorage = {
    isUnlocked: () => true,
    get: async () => structuredClone(localIdentity),
    encryptForCloud: async (id, value) => ({ version: 1, algorithm: "AES-GCM-256", iv: "i".repeat(16), ciphertext: "c".repeat(80) }),
    decryptFromCloud: async (id, payload) => structuredClone(remoteRows[0].decodedIdentity)
  };
  globalThis.CCEcdh = {
    exportIdentityForCloud: async () => ({ version: 1, algorithm: "AES-GCM-256", iv: "i".repeat(16), ciphertext: "c".repeat(80) })
  };
  globalThis.mockClient = {
    auth: { getUser: async () => ({ data: { user: { id: userId, is_anonymous: anonymous, identities: anonymous ? [] : [{ provider: "google" }] } }, error: null }) },
    from(table) {
      if (table === "couple_member_public_keys") return {
        select() { return this; },
        eq() { return this; },
        async maybeSingle() { return { data: { couple_id: coupleId, user_id: userId, key_version: 1, curve: "P-256", public_key: localIdentity.publicKey, fingerprint }, error: null }; }
      };
      assert.equal(table, "user_crypto_private_keys");
      return {
        select() { return this; },
        eq() { return this; },
        async maybeSingle() { return { data: remoteRows[0] || null, error: null }; },
        async insert(row) { remoteRows.push({ ...structuredClone(row), decodedIdentity: structuredClone(localIdentity) }); return { error: null }; },
        update(values) {
          return {
            eq() { return this; },
            select() { return this; },
            async maybeSingle() {
              Object.assign(remoteRows[0], structuredClone(values));
              return { data: { user_id: userId }, error: null };
            }
          };
        }
      };
    }
  };
}

test("não envia backup enquanto a identidade for anônima", async () => {
  setup();
  anonymous = true;
  await assert.rejects(
    globalThis.CCSecureCloudVault.publish(globalThis.mockClient, coupleId, userId),
    /Vincule esta identidade/
  );
  assert.equal(remoteRows.length, 0);
});

test("cria backup somente com envelopes criptografados", async () => {
  setup();
  const result = await globalThis.CCSecureCloudVault.publish(globalThis.mockClient, coupleId, userId);
  assert.deepEqual(result, { saved: true, created: true });
  assert.equal(remoteRows.length, 1);
  assert.equal(remoteRows[0].user_id, userId);
  assert.equal(Object.hasOwn(remoteRows[0].encrypted_private_key, "d"), false);
  assert.equal(Object.hasOwn(remoteRows[0].vault, "masterPassword"), false);
});

test("atualiza somente o envelope do cofre se a identidade remota for a mesma", async () => {
  setup();
  remoteRows.push({
    user_id: userId,
    vault: { version: 1, passwordEnvelope: { old: true }, recoveryEnvelope: { old: true } },
    encrypted_private_key: { version: 1, algorithm: "AES-GCM-256", iv: "i".repeat(16), ciphertext: "c".repeat(80) },
    decodedIdentity: structuredClone(localIdentity),
    key_version: 1
  });
  vault = { version: 1, passwordEnvelope: { newer: true }, recoveryEnvelope: { newer: true } };
  const result = await globalThis.CCSecureCloudVault.publish(globalThis.mockClient, coupleId, userId);
  assert.deepEqual(result, { saved: true, created: false });
  assert.deepEqual(remoteRows[0].vault, vault);
});

test("bloqueia atualização se a identidade remota não corresponder", async () => {
  setup();
  remoteRows.push({
    user_id: userId,
    vault,
    encrypted_private_key: { version: 1, algorithm: "AES-GCM-256", iv: "i".repeat(16), ciphertext: "c".repeat(80) },
    decodedIdentity: { ...localIdentity, fingerprint: "B".repeat(64) },
    key_version: 1
  });
  await assert.rejects(
    globalThis.CCSecureCloudVault.publish(globalThis.mockClient, coupleId, userId),
    /não corresponde/
  );
});
