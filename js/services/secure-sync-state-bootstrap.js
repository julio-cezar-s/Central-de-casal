(function (root) {
  "use strict";

  async function migrateLinked(userId, coupleId) {
    if (!root.CCSecureVault || typeof root.CCSecureVault.isUnlocked !== "function" ||
        !root.CCSecureVault.isUnlocked()) {
      return Object.freeze({ skipped: true, reason: "vault_locked" });
    }
    if (!root.CCSecureStorage || !root.CCSecureStorage.isUnlocked() ||
        !root.CCSecureSyncState || typeof root.CCSecureSyncState.migrateLegacy !== "function") {
      throw new Error("O armazenamento seguro do estado de sincronização não está disponível.");
    }
    const result = await root.CCSecureSyncState.migrateLegacy(userId, coupleId);
    return Object.freeze({ skipped: false, ...result });
  }

  root.CCSecureSyncStateBootstrap = Object.freeze({ migrateLinked });
}(typeof globalThis !== "undefined" ? globalThis : this));
