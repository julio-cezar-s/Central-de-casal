const test = require("node:test");
const assert = require("node:assert/strict");

delete globalThis.CCSecureSyncStateBootstrap;

test("bootstrap de sincronização: não acessa o armazenamento com cofre bloqueado", async () => {
  globalThis.CCSecureVault = { isUnlocked: () => false };
  globalThis.CCSecureStorage = { isUnlocked: () => false };
  globalThis.CCSecureSyncState = { async migrateLegacy() { throw new Error("não deveria executar"); } };
  require("../js/services/secure-sync-state-bootstrap.js");
  const result = await globalThis.CCSecureSyncStateBootstrap.migrateLinked(
    "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "11111111-1111-4111-8111-111111111111"
  );
  assert.deepEqual(result, { skipped: true, reason: "vault_locked" });
});

test("bootstrap de sincronização: migra somente com o cofre desbloqueado", async () => {
  globalThis.CCSecureVault = { isUnlocked: () => true };
  globalThis.CCSecureStorage = { isUnlocked: () => true };
  let calls = 0;
  globalThis.CCSecureSyncState = {
    async migrateLegacy(userId, coupleId) {
      calls++;
      return { migrated: ["outbox"], alreadyPresent: [], absent: ["keys"] };
    }
  };
  const result = await globalThis.CCSecureSyncStateBootstrap.migrateLinked(
    "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "11111111-1111-4111-8111-111111111111"
  );
  assert.equal(calls, 1);
  assert.deepEqual(result.migrated, ["outbox"]);
  assert.equal(result.skipped, false);
});

test("bootstrap de sincronização: falha fechada se serviço seguro estiver ausente", async () => {
  globalThis.CCSecureVault = { isUnlocked: () => true };
  globalThis.CCSecureStorage = { isUnlocked: () => true };
  globalThis.CCSecureSyncState = null;
  await assert.rejects(
    globalThis.CCSecureSyncStateBootstrap.migrateLinked(
      "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
      "11111111-1111-4111-8111-111111111111"
    ),
    /não está disponível/
  );
});
