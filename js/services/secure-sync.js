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

  function validDate(value) {
    if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value) || value.slice(0, 4) === "0000") return false;
    const parsed = new Date(value + "T00:00:00Z");
    return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
  }

  function validateRecordData(type, data) {
    const allowed = {
      alert: ["sint", "lvl", "note", "date", "time", "seen"],
      wellbeing: ["sint", "mot", "need", "lvl", "note", "date", "time", "seen"],
      note: ["from", "txt", "date", "time", "seen"],
      idea: ["c", "ti", "note", "who", "done"],
      mood: ["date", "value"],
      cycle_history: ["date"],
      libido: ["date", "role", "value"]
    }[type];
    if (!allowed || !data || typeof data !== "object" || Array.isArray(data)) {
      throw new TypeError("Dados do registro criptografado possuem formato inválido.");
    }
    if (Object.keys(data).some(key => !allowed.includes(key))) {
      throw new TypeError("O registro contém um campo não permitido para sua categoria.");
    }
    const text = (key, max, min = 0) => {
      if (Object.prototype.hasOwnProperty.call(data, key) &&
          (typeof data[key] !== "string" || data[key].length < min || data[key].length > max)) {
        throw new TypeError("Campo de texto inválido no registro " + type + ": " + key);
      }
    };
    const integer = (key, min, max, required = false) => {
      if ((required || Object.prototype.hasOwnProperty.call(data, key)) &&
          (!Number.isInteger(data[key]) || data[key] < min || data[key] > max)) {
        throw new TypeError("Campo numérico inválido no registro " + type + ": " + key);
      }
    };
    const strings = key => {
      if (!Object.prototype.hasOwnProperty.call(data, key)) return;
      if (!Array.isArray(data[key]) || data[key].length > 20 ||
          data[key].some(value => typeof value !== "string" || value.length > 80)) {
        throw new TypeError("Lista de textos inválida no registro " + type + ": " + key);
      }
    };
    const bool = key => {
      if (Object.prototype.hasOwnProperty.call(data, key) && typeof data[key] !== "boolean") {
        throw new TypeError("Campo booleano inválido no registro " + type + ": " + key);
      }
    };
    const date = () => {
      if (!validDate(data.date)) throw new TypeError("Data inválida no registro " + type + ".");
    };
    if (type === "alert" || type === "wellbeing") {
      strings("sint");
      if (type === "wellbeing") { strings("mot"); strings("need"); }
      integer("lvl", 0, 3);
      text("note", 2000);
      if (Object.prototype.hasOwnProperty.call(data, "date") && !validDate(data.date)) {
        throw new TypeError("Data inválida no registro " + type + ".");
      }
      if (Object.prototype.hasOwnProperty.call(data, "time") &&
          (typeof data.time !== "string" || !/^([01]\d|2[0-3]):[0-5]\d$/.test(data.time))) {
        throw new TypeError("Horário inválido no registro " + type + ".");
      }
      bool("seen");
    } else if (type === "note") {
      text("from", 3, 1); text("txt", 500, 1);
      if (typeof data.txt !== "string" || data.txt.length < 1 || data.txt.length > 500) throw new TypeError("Texto do recado obrigatório ou inválido.");
      if (!["ela", "ele"].includes(data.from)) throw new TypeError("Remetente inválido no recado.");
      if (Object.prototype.hasOwnProperty.call(data, "date") && !validDate(data.date)) {
        throw new TypeError("Data inválida no recado.");
      }
      if (Object.prototype.hasOwnProperty.call(data, "time") &&
          (typeof data.time !== "string" || !/^([01]\d|2[0-3]):[0-5]\d$/.test(data.time))) {
        throw new TypeError("Horário inválido no recado.");
      }
      bool("seen");
    } else if (type === "idea") {
      text("c", 3, 1); text("ti", 60, 1); text("note", 120); text("who", 40); bool("done");
      if (typeof data.ti !== "string" || data.ti.length < 1 || data.ti.length > 60) throw new TypeError("Título da ideia obrigatório ou inválido.");
      if (!["fil", "lug", "pre", "com", "out"].includes(data.c)) {
        throw new TypeError("Categoria de ideia inválida.");
      }
    } else if (type === "mood") {
      date(); integer("value", 1, 5, true);
    } else if (type === "cycle_history") {
      date();
    } else if (type === "libido") {
      date(); text("role", 3, 1); integer("value", 1, 5, true);
      if (!["ela", "ele"].includes(data.role)) throw new TypeError("Papel de libido inválido.");
    }
    return true;
  }

  function buildLocalRecords(state, cloudState) {
    if (!state || typeof state !== "object" || Array.isArray(state)) {
      throw new TypeError("O estado local do casal está indisponível.");
    }
    const records = [];
    const add = (type, key, data) => {
      const record = { record_type: type, record_key: String(key), data };
      localIdentity(record);
      validateRecordData(type, data);
      records.push(record);
    };
    const addList = (stateKey, type, fields) => {
      const list = Array.isArray(state[stateKey]) ? state[stateKey] : [];
      list.forEach(item => {
        if (!item || typeof item !== "object" || Array.isArray(item)) return;
        let localId = item._ccSyncId || item.id;
        if (localId === undefined || localId === null || String(localId) === "") {
          if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
            throw new Error("Não foi possível criar uma identidade local segura para um registro.");
          }
          localId = root.crypto.randomUUID();
          item._ccSyncId = localId;
        }
        const data = {};
        fields.forEach(field => {
          if (!Object.prototype.hasOwnProperty.call(item, field)) return;
          const value = item[field];
          if (Array.isArray(value)) data[field] = value.slice();
          else if (typeof value === "string" || typeof value === "boolean" ||
              (typeof value === "number" && Number.isFinite(value))) data[field] = value;
        });
        add(type, String(localId), data);
      });
    };

    addList("alerts", "alert", ["sint", "lvl", "note", "date", "time", "seen"]);
    addList("me", "wellbeing", ["sint", "mot", "need", "lvl", "note", "date", "time", "seen"]);
    addList("rec", "note", ["from", "txt", "date", "time", "seen"]);
    addList("ideas", "idea", ["c", "ti", "note", "who", "done"]);

    const moods = state.ck && typeof state.ck === "object" && !Array.isArray(state.ck) ? state.ck : {};
    Object.entries(moods).forEach(([date, value]) => {
      if (!validDate(date) || !Number.isInteger(Number(value)) || Number(value) < 1 || Number(value) > 5) return;
      add("mood", "cc1:mood:all:" + date, { date, value: Number(value) });
    });
    (Array.isArray(state.hist) ? state.hist : []).forEach(date => {
      if (validDate(date)) add("cycle_history", "cc1:cycle_history:all:" + date, { date });
    });

    const role = cloudState && cloudState.phase === "linked" &&
      cloudState.personRole === state.role && ["ela", "ele"].includes(cloudState.personRole)
      ? cloudState.personRole : null;
    const sharingEnabled = !!(role && cloudState.libidoShareEnabled === true);
    if (sharingEnabled) {
      const libido = state.lib && typeof state.lib === "object" && !Array.isArray(state.lib) ? state.lib : {};
      Object.entries(libido).forEach(([date, values]) => {
        if (!validDate(date) || !values || typeof values !== "object" || Array.isArray(values)) return;
        const value = values[role];
        if (!Number.isInteger(Number(value)) || Number(value) < 1 || Number(value) > 5) return;
        add("libido", "cc1:libido:" + role + ":" + date, { date, role, value: Number(value) });
      });
    }
    return records;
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
      validateRecordData(item.record_type, item.data);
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
    const mapping = await readMap(couple);
    const reverse = new Map();
    Object.entries(mapping.keys).forEach(([localKey, remoteId]) => {
      const separator = localKey.indexOf(":");
      if (separator < 1) throw new Error("O mapa de sincronização contém uma identidade local inválida.");
      const identity = { type: localKey.slice(0, separator), key: localKey.slice(separator + 1) };
      const previous = reverse.get(remoteId);
      if (previous && (previous.type !== identity.type || previous.key !== identity.key)) {
        throw new Error("O mapa de sincronização associa mais de um registro local à mesma chave remota.");
      }
      reverse.set(remoteId, identity);
    });
    let mappingChanged = false;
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
      validateRecordData(row.record_type, data);
      const mappedIdentity = reverse.get(opened.recordId);
      if (mappedIdentity && mappedIdentity.type !== row.record_type) {
        throw new Error("A chave remota está associada a uma categoria local diferente.");
      }
      const localKey = mappedIdentity ? mappedIdentity.key : opened.recordId;
      if (!mappedIdentity) {
        const identity = row.record_type + ":" + localKey;
        const existing = mapping.keys[identity];
        if (existing && existing !== opened.recordId) {
          throw new Error("O registro remoto colide com um identificador local já associado.");
        }
        mapping.keys[identity] = opened.recordId;
        reverse.set(opened.recordId, { type: row.record_type, key: localKey });
        mappingChanged = true;
      }
      output.push(Object.freeze({
        record_type: row.record_type,
        record_key: localKey,
        data: Object.freeze(data),
        revision: row.revision,
        deleted_at: row.deleted_at || null,
        updated_at: row.updated_at
      }));
    }
    if (mappingChanged) await root.CCSecureStorage.put(mapId(couple), mapping);
    return output;
  }

  root.CCSecureSync = Object.freeze({
    buildLocalRecords,
    sealRecords,
    openRows
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
