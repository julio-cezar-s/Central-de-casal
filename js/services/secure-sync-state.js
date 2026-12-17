(function (root) {
  "use strict";

  const VERSION = 1;
  const NAMES = Object.freeze([
    "keys", "outbox", "snapshot", "remote", "revisions",
    "conflicts", "resolutions", "import"
  ]);
  const PREFIX = "secure-sync-state:v1:";
  const locks = new Map();

  function dependencies() {
    if (!root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de acessar o estado da sincronização.");
    }
  }

  function uuid(value, label) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError(label + " inválido.");
    }
    return value.toLowerCase();
  }

  function storageId(userId, coupleId, name) {
    const user = uuid(userId, "Identificador do usuário");
    const couple = uuid(coupleId, "Identificador do casal");
    if (!NAMES.includes(name)) throw new TypeError("Tipo de estado de sincronização não permitido.");
    return PREFIX + user + ":" + couple + ":" + name;
  }

  function clone(value) {
    return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
  }

  async function read(userId, coupleId, name, fallback = {}) {
    dependencies();
    const id = storageId(userId, coupleId, name);
    const stored = await root.CCSecureStorage.get(id);
    if (stored === null) return clone(fallback);
    if (!stored || stored.version !== VERSION || stored.userId !== uuid(userId, "Identificador do usuário") ||
        stored.coupleId !== uuid(coupleId, "Identificador do casal") ||
        stored.name !== name || !Object.prototype.hasOwnProperty.call(stored, "value")) {
      throw new Error("O estado criptografado da sincronização está inválido ou corrompido (" + name + ").");
    }
    return clone(stored.value);
  }

  async function write(userId, coupleId, name, value) {
    dependencies();
    const id = storageId(userId, coupleId, name);
    if (value === undefined) throw new TypeError("Não é permitido gravar estado indefinido.");
    const record = {
      version: VERSION,
      userId: uuid(userId, "Identificador do usuário"),
      coupleId: uuid(coupleId, "Identificador do casal"),
      name,
      value: clone(value)
    };
    await root.CCSecureStorage.put(id, record);
    return true;
  }

  async function update(userId, coupleId, name, updater, fallback = {}) {
    dependencies();
    if (typeof updater !== "function") throw new TypeError("A atualização do estado precisa ser uma função.");
    const id = storageId(userId, coupleId, name);
    const previous = locks.get(id) || Promise.resolve();
    let release;
    const gate = new Promise(resolve => { release = resolve; });
    const current = previous.then(() => gate);
    locks.set(id, current);
    await previous;
    try {
      const value = await read(userId, coupleId, name, fallback);
      const next = await updater(value);
      await write(userId, coupleId, name, next);
      return clone(next);
    } finally {
      release();
      if (locks.get(id) === current) locks.delete(id);
    }
  }

  root.CCSecureSyncState = Object.freeze({
    names: NAMES,
    read,
    write,
    update
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
