(function (root) {
  "use strict";

  const VAULT_STORAGE_KEY = "cc-master-vault-v1";
  let pendingCreation = null;

  const LEGACY_KEYS = [
    "ciclo-v1",
    "ciclo-v1-backup",
    "cc-sync-keys-v1",
    "cc-sync-outbox-v1",
    "cc-sync-snapshot-v1",
    "cc-sync-revisions-v1",
    "cc-sync-remote-v1",
    "cc-sync-conflicts-v1",
    "cc-sync-resolutions-v1",
    "cc-sync-import-approved-v1"
  ];

  function dependencies() {
    if (!root.CCKeyVault || !root.CCSecureStorage) {
      throw new Error("Os serviços do cofre seguro não foram carregados.");
    }
  }

  function readVault() {
    let raw;
    try { raw = root.localStorage.getItem(VAULT_STORAGE_KEY); }
    catch (error) { throw new Error("Não foi possível acessar as configurações do cofre."); }
    if (!raw) return null;
    try {
      const value = JSON.parse(raw);
      if (!value || value.version !== 1 || !value.vault ||
          !value.vault.passwordEnvelope || !value.vault.recoveryEnvelope) {
        throw new Error("Formato inválido.");
      }
      return value;
    } catch (error) {
      throw new Error("O cofre local está corrompido. Os dados originais foram preservados; não reinstale o aplicativo.");
    }
  }

  function writeVault(vault) {
    try { root.localStorage.setItem(VAULT_STORAGE_KEY, JSON.stringify({ version: 1, vault })); }
    catch (error) { throw new Error("Não foi possível salvar o cofre. Libere espaço no aparelho e tente novamente."); }
  }

  function migrationKeys() {
    const found = new Set(LEGACY_KEYS);
    try {
      for (let i = 0; i < root.localStorage.length; i += 1) {
        const key = root.localStorage.key(i);
        if (key && /^cc-sync-(keys|outbox|snapshot|revisions|remote|conflicts|resolutions|import-approved)-v1:/.test(key)) {
          found.add(key);
        }
      }
    } catch (error) {
      throw new Error("Não foi possível listar os dados locais para migração.");
    }
    return Array.from(found);
  }

  async function create(masterPassword) {
    dependencies();
    if (readVault()) throw new Error("Este aparelho já possui um cofre. Desbloqueie-o ou use a recuperação.");
    if (pendingCreation) throw new Error("Já existe uma criação de cofre aguardando confirmação.");
    pendingCreation = await root.CCKeyVault.createVault(masterPassword);
    return { recoveryCode: pendingCreation.recoveryCode, readyForConfirmation: true };
  }

  async function activatePreparedCreation() {
    dependencies();
    if (!pendingCreation) throw new Error("A criação do cofre expirou. Recarregue a página e tente novamente.");
    const prepared = pendingCreation;
    writeVault(prepared.vault);
    try {
      await root.CCSecureStorage.unlock(prepared.dataKey);
      const migrated = await migrate();
      pendingCreation = null;
      return { unlocked: true, migrated };
    } catch (error) {
      lock();
      throw error;
    }
  }

  async function unlock(masterPassword) {
    dependencies();
    const saved = readVault();
    if (!saved) throw new Error("Ainda não existe um cofre neste aparelho.");
    const key = await root.CCKeyVault.unlockWithPassword(masterPassword, saved.vault);
    await root.CCSecureStorage.unlock(key);
    return { unlocked: true, migrationNeeded: await migrationNeeded() };
  }

  async function recover(recoveryCode, newMasterPassword) {
    dependencies();
    const saved = readVault();
    if (!saved) throw new Error("Ainda não existe um cofre neste aparelho.");
    const key = await root.CCKeyVault.unlockWithRecovery(recoveryCode, saved.vault);
    const envelope = await root.CCKeyVault.changeMasterPassword(key, newMasterPassword);
    const updated = root.CCKeyVault.replacePasswordEnvelope(saved.vault, envelope);
    writeVault(updated);
    await root.CCSecureStorage.unlock(key);
    return { unlocked: true, migrationNeeded: await migrationNeeded() };
  }

  async function migrationNeeded() {
    const ids = migrationKeys().filter(id => root.localStorage.getItem(id) !== null);
    for (const id of ids) {
      if (await root.CCSecureStorage.get(id) === null) return true;
    }
    return false;
  }

  async function migrate() {
    dependencies();
    const ids = migrationKeys().filter(id => root.localStorage.getItem(id) !== null);
    const result = await root.CCSecureStorage.migrateLocalStorage(ids);
    return { ...result, originalsPreserved: true };
  }

  async function verifyMigration() {
    dependencies();
    const ids = migrationKeys().filter(id => root.localStorage.getItem(id) !== null);
    for (const id of ids) {
      const raw = root.localStorage.getItem(id);
      const encrypted = await root.CCSecureStorage.get(id);
      if (encrypted === null || JSON.stringify(encrypted) !== JSON.stringify(JSON.parse(raw))) {
        throw new Error("A conferência falhou em " + id + ". Nenhum dado original foi removido.");
      }
    }
    return { verified: ids.length, safeToSwitch: true };
  }

  async function removeVerifiedLegacyCopies() {
    const verification = await verifyMigration();
    if (!verification.safeToSwitch) throw new Error("Migração ainda não verificada.");
    return root.CCSecureStorage.removeMigratedLegacy(migrationKeys());
  }

  function exportForCloud() {
    const saved = readVault();
    if (!saved) throw new Error("Ainda não existe um cofre neste aparelho.");
    return JSON.parse(JSON.stringify(saved.vault));
  }

  function installRecoveredVault(vault) {
    dependencies();
    if (readVault()) throw new Error("Este aparelho já possui um cofre. Nenhum dado foi sobrescrito.");
    if (!vault || vault.version !== 1 || !vault.passwordEnvelope || !vault.recoveryEnvelope) {
      throw new Error("O cofre recuperado possui formato inválido.");
    }
    writeVault(vault);
    return true;
  }

  function lock() {
    if (root.CCSecureStorage) root.CCSecureStorage.lock();
  }

  root.CCSecureVault = Object.freeze({
    hasVault: () => !!readVault(),
    isUnlocked: () => !!(root.CCSecureStorage && root.CCSecureStorage.isUnlocked()),
    create,
    activatePreparedCreation,
    unlock,
    recover,
    migrationNeeded,
    migrate,
    verifyMigration,
    exportForCloud,
    installRecoveredVault,
    removeVerifiedLegacyCopies,
    lock
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
