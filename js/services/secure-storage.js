(function (root) {
  "use strict";

  const DB_NAME = "central-de-casal-secure-v1";
  const DB_VERSION = 1;
  const STORE_NAME = "encrypted_records";
  const FORMAT_VERSION = 1;
  let databasePromise = null;
  let dataKey = null;

  function requireCrypto() {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    if (!root.indexedDB) throw new Error("Este navegador não oferece armazenamento seguro compatível.");
    return root.CCCrypto;
  }

  function openDatabase() {
    requireCrypto();
    if (databasePromise) return databasePromise;
    databasePromise = new Promise((resolve, reject) => {
      const request = root.indexedDB.open(DB_NAME, DB_VERSION);
      request.onupgradeneeded = () => {
        const db = request.result;
        if (!db.objectStoreNames.contains(STORE_NAME)) {
          db.createObjectStore(STORE_NAME, { keyPath: "id" });
        }
      };
      request.onsuccess = () => {
        const db = request.result;
        db.onversionchange = () => db.close();
        resolve(db);
      };
      request.onerror = () => {
        databasePromise = null;
        reject(request.error || new Error("Não foi possível abrir o armazenamento criptografado."));
      };
      request.onblocked = () => {
        databasePromise = null;
        reject(new Error("Feche outras abas da Central de Casal para atualizar o armazenamento seguro."));
      };
    });
    return databasePromise;
  }

  function transaction(db, mode, operation) {
    return new Promise((resolve, reject) => {
      const tx = db.transaction(STORE_NAME, mode);
      const store = tx.objectStore(STORE_NAME);
      let result;
      try { result = operation(store); }
      catch (error) { reject(error); return; }
      tx.oncomplete = () => resolve(result && result.result);
      tx.onerror = () => reject(tx.error || new Error("Falha no armazenamento criptografado."));
      tx.onabort = () => reject(tx.error || new Error("Operação criptográfica cancelada."));
    });
  }

  function requireUnlocked() {
    if (!dataKey) throw new Error("O armazenamento permanece bloqueado até a chave mestra ser desbloqueada.");
    return dataKey;
  }

  async function unlock(rawDataKey) {
    const crypto = requireCrypto();
    const key = await crypto.importDataKey(rawDataKey);
    dataKey = key;
    return true;
  }

  function lock() {
    dataKey = null;
  }

  async function put(id, value) {
    const key = requireUnlocked();
    if (typeof id !== "string" || !id || id.length > 200) throw new TypeError("Identificador de armazenamento inválido.");
    const plaintext = JSON.stringify(value);
    const encrypted = await root.CCCrypto.encryptText(key, plaintext, "local-store:" + id);
    const db = await openDatabase();
    await transaction(db, "readwrite", store => store.put({
      id,
      version: FORMAT_VERSION,
      encrypted,
      updatedAt: Date.now()
    }));
    return true;
  }

  async function get(id) {
    const key = requireUnlocked();
    const db = await openDatabase();
    const record = await new Promise((resolve, reject) => {
      const request = db.transaction(STORE_NAME, "readonly").objectStore(STORE_NAME).get(id);
      request.onsuccess = () => resolve(request.result || null);
      request.onerror = () => reject(request.error || new Error("Não foi possível ler o armazenamento criptografado."));
    });
    if (!record) return null;
    if (record.version !== FORMAT_VERSION || !record.encrypted) {
      throw new Error("Registro criptografado incompatível; os dados foram preservados.");
    }
    const plaintext = await root.CCCrypto.decryptText(key, record.encrypted, "local-store:" + id);
    try { return JSON.parse(plaintext); }
    catch (error) { throw new Error("Registro descriptografado inválido; os dados foram preservados."); }
  }

  async function remove(id) {
    requireUnlocked();
    const db = await openDatabase();
    await transaction(db, "readwrite", store => store.delete(id));
  }

  async function keys() {
    requireUnlocked();
    const db = await openDatabase();
    return new Promise((resolve, reject) => {
      const request = db.transaction(STORE_NAME, "readonly").objectStore(STORE_NAME).getAllKeys();
      request.onsuccess = () => resolve(request.result || []);
      request.onerror = () => reject(request.error || new Error("Não foi possível listar os registros criptografados."));
    });
  }

  async function migrateLocalStorage(storageKeys) {
    requireUnlocked();
    if (!Array.isArray(storageKeys) || storageKeys.some(key => typeof key !== "string" || !key)) {
      throw new TypeError("Lista de chaves antigas inválida.");
    }
    const migrated = [];
    for (const id of storageKeys) {
      const raw = root.localStorage.getItem(id);
      if (raw === null) continue;
      let value;
      try { value = JSON.parse(raw); }
      catch (error) { throw new Error("O dado antigo " + id + " não é JSON válido. Nada foi removido."); }
      await put(id, value);
      const verification = await get(id);
      if (JSON.stringify(verification) !== JSON.stringify(value)) {
        throw new Error("A verificação de migração falhou para " + id + ". O original foi preservado.");
      }
      migrated.push(id);
    }
    return { migrated, originalsPreserved: true };
  }

  async function encryptForCloud(userId, value) {
    const key = requireUnlocked();
    if (typeof userId !== "string" || !/^[0-9a-f-]{36}$/i.test(userId)) {
      throw new TypeError("Identificador da conta inválido.");
    }
    return root.CCCrypto.encryptText(
      key,
      JSON.stringify(value),
      "cloud-vault:v1:" + userId.toLowerCase()
    );
  }

  async function decryptFromCloud(userId, payload) {
    const key = requireUnlocked();
    if (typeof userId !== "string" || !/^[0-9a-f-]{36}$/i.test(userId)) {
      throw new TypeError("Identificador da conta inválido.");
    }
    const plaintext = await root.CCCrypto.decryptText(
      key,
      payload,
      "cloud-vault:v1:" + userId.toLowerCase()
    );
    try { return JSON.parse(plaintext); }
    catch (error) { throw new Error("A cópia criptografada da identidade está corrompida."); }
  }

  async function removeMigratedLegacy(storageKeys) {
    requireUnlocked();
    if (!Array.isArray(storageKeys) || storageKeys.some(key => typeof key !== "string" || !key)) {
      throw new TypeError("Lista de chaves antigas inválida.");
    }
    for (const id of storageKeys) {
      if (root.localStorage.getItem(id) === null) continue;
      const encrypted = await get(id);
      if (encrypted === null) throw new Error("A cópia criptografada de " + id + " não foi encontrada. O original foi preservado.");
    }
    storageKeys.forEach(id => root.localStorage.removeItem(id));
    return { removed: storageKeys.length };
  }

  root.CCSecureStorage = Object.freeze({
    unlock,
    lock,
    isUnlocked: () => !!dataKey,
    put,
    get,
    remove,
    keys,
    migrateLocalStorage,
    removeMigratedLegacy,
    encryptForCloud,
    decryptFromCloud
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
