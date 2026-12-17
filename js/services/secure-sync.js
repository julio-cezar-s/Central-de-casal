(function (root) {
  "use strict";

  const VERSION = 1;
  const MAP_PREFIX = "secure-sync-record-map:v1:";
  const RECORD_TYPES = Object.freeze(["alert", "wellbeing", "note", "idea", "mood", "cycle_history", "libido"]);

  function requireDependencies() {
    if (!root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de sincronizar dados criptografados.");
    }
    if (!root.CCSecureEpochVault || !root.CCSecureRecords) {
      throw new Error("Os serviços de chave compartilhada ainda não estão disponíveis.");
    }
  }

  function uuid(value, label) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError(label + " inválido.");
    }
    return value.toLowerCase();
  }

  function epochNumber(value) {
    if (!Number.isSafeInteger(value) || value < 1 || value > 2147483647) {
      throw new TypeError("Época criptográfica inválida.");
    }
    return value;
  }

  function mapId(coupleId) {
    return MAP_PREFIX + uuid(coupleId, "Identificador do casal");
  }

  function localIdentity(record) {
    if (!record || typeof record !== "object" || Array.isArray(record) ||
        !RECORD_TYPES.includes(record.record_type) ||
        typeof record.record_key !== "string" ||
        !record.record_key.trim() || record.record_key.length > 160) {
      throw new TypeError("Registro local sem categoria ou identificador estável válido.");
    }
    return record.record_type + ":" + record.record_key;
  }

  async function readMap(coupleId) {
    const stored = await root.CCSecureStorage.get(mapId(coupleId));
    if (stored === null) return { version: VERSION, coupleId: uuid(coupleId, "Identificador do casal"), keys: {} };
    if (!stored || stored.version !== VERSION || stored.coupleId !== uuid(coupleId, "Identificador do casal") ||
        !stored.keys || typeof stored.keys !== "object" || Array.isArray(stored.keys)) {
      throw new Error("O mapa local de identificadores criptografados está inválido.");
    }
    Object.entries(stored.keys).forEach(([key, value]) => {
      if (!key || typeof value !== "string" ||
          !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
        throw new Error("O mapa local contém um identificador criptográfico inválido.");
      }
    });
    return stored;
  }

  async function sealRecords(coupleId, epoch, records) {
    requireDependencies();
    const couple = uuid(coupleId, "Identificador do casal");
    const currentEpoch = epochNumber(epoch);
    if (!Array.isArray(records)) throw new TypeError("A lista de registros precisa ser um array.");
    const dataKey = await root.CCSecureEpochVault.load(couple, currentEpoch);
    if (!dataKey) throw new Error("A chave compartilhada desta época não está disponível neste aparelho.");

    const mapping = await readMap(couple);
    const seen = new Set();
    let changed = false;
    const output = [];

    for (const item of records) {
      const identity = localIdentity(item);
      if (seen.has(identity)) throw new Error("A lista contém o mesmo registro local mais de uma vez.");
      seen.add(identity);
      if (!item.data || typeof item.data !== "object" || Array.isArray(item.data) ||
          Object.prototype.hasOwnProperty.call(item.data, "record_type")) {
        throw new TypeError("Os dados do registro local possuem formato inválido.");
      }
      let remoteId = mapping.keys[identity];
      if (!remoteId) {
        if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
          throw new Error("Este aparelho não oferece identificadores aleatórios seguros.");
        }
        remoteId = uuid(root.crypto.randomUUID(), "Identificador criptográfico");
        mapping.keys[identity] = remoteId;
        changed = true;
      }
      const encrypted = await root.CCSecureRecords.sealRecord(
        dataKey, couple, currentEpoch, { record_type: item.record_type, ...item.data }, remoteId
      );
      output.push(Object.freeze({
        record_type: encrypted.record_type,
        record_key: encrypted.record_key,
        data: encrypted.data
      }));
    }

    if (changed) await root.CCSecureStorage.put(mapId(couple), mapping);
    return output;
  }

  async function openRows(coupleId, rows) {
    requireDependencies();
    const couple = uuid(coupleId, "Identificador do casal");
    if (!Array.isArray(rows)) throw new TypeError("A lista remota precisa ser um array.");
    const keys = new Map();
    const output = [];

    for (const row of rows) {
      if (!row || !RECORD_TYPES.includes(row.record_type)) {
        throw new Error("A resposta remota contém uma categoria de registro inválida.");
      }
      uuid(row.record_key, "Identificador remoto");
      if (!row.data || typeof row.data !== "object" || Array.isArray(row.data)) {
        throw new Error("A resposta remota não contém um envelope válido.");
      }
      const currentEpoch = epochNumber(row.data.epoch);
      if (!keys.has(currentEpoch)) {
        const key = await root.CCSecureEpochVault.load(couple, currentEpoch);
        if (!key) throw new Error("A chave da época " + currentEpoch + " não está disponível neste aparelho.");
        keys.set(currentEpoch, key);
      }
      const opened = await root.CCSecureRecords.openRecord(keys.get(currentEpoch), couple, row);
      const record = opened.record;
      const data = { ...record };
      delete data.record_type;
      output.push(Object.freeze({
        record_type: row.record_type,
        record_key: opened.recordId,
        data: Object.freeze(data),
        revision: row.revision,
        deleted_at: row.deleted_at || null,
        updated_at: row.updated_at
      }));
    }
    return output;
  }

  root.CCSecureSync = Object.freeze({
    sealRecords,
    openRows
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
