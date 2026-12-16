(function (root) {
  "use strict";

  const VERSION = 1;
  const STORAGE_PREFIX = "shared-epoch-key:";

  function requireDependencies() {
    if (!root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de acessar as chaves compartilhadas.");
    }
    if (!root.CCSecureRecords || !root.CCCrypto) {
      throw new Error("Os serviços de criptografia compartilhada não foram carregados.");
    }
  }

  function requireCoupleId(value) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError("Identificador do casal inválido.");
    }
    return value.toLowerCase();
  }

  function requireEpoch(value) {
    if (!Number.isSafeInteger(value) || value < 1) throw new TypeError("Época criptográfica inválida.");
    return value;
  }

  function storageId(coupleId, epoch) {
    return STORAGE_PREFIX + requireCoupleId(coupleId) + ":" + requireEpoch(epoch);
  }

  async function save(coupleId, epoch, rawKey) {
    requireDependencies();
    if (!(rawKey instanceof Uint8Array) || rawKey.length !== 32) {
      throw new TypeError("A chave compartilhada precisa ter 256 bits.");
    }
    const id = storageId(coupleId, epoch);
    if (await root.CCSecureStorage.get(id) !== null) {
      throw new Error("Esta época já possui uma chave neste aparelho. A chave existente não será substituída.");
    }
    await root.CCSecureStorage.put(id, {
      version: VERSION,
      coupleId: requireCoupleId(coupleId),
      epoch,
      rawKey: Array.from(rawKey)
    });
    return { saved: true, coupleId: requireCoupleId(coupleId), epoch };
  }

  async function create(coupleId, epoch) {
    requireDependencies();
    const id = storageId(coupleId, epoch);
    if (await root.CCSecureStorage.get(id) !== null) {
      throw new Error("Esta época já possui uma chave neste aparelho. Não será substituída.");
    }
    const generated = await root.CCSecureRecords.createEpochKey();
    await save(coupleId, epoch, generated.rawKey);
    generated.rawKey.fill(0);
    return { created: true, coupleId: requireCoupleId(coupleId), epoch };
  }

  async function load(coupleId, epoch) {
    requireDependencies();
    const id = storageId(coupleId, epoch);
    const stored = await root.CCSecureStorage.get(id);
    if (!stored) return null;
    if (stored.version !== VERSION || stored.coupleId !== requireCoupleId(coupleId) ||
        stored.epoch !== requireEpoch(epoch) || !Array.isArray(stored.rawKey) ||
        stored.rawKey.length !== 32 ||
        stored.rawKey.some(value => !Number.isInteger(value) || value < 0 || value > 255)) {
      throw new Error("A chave local da época está inválida ou corrompida.");
    }
    const rawKey = new Uint8Array(stored.rawKey);
    try { return await root.CCCrypto.importDataKey(rawKey); }
    finally {
      rawKey.fill(0);
      stored.rawKey.fill(0);
    }
  }

  async function wrapForMember(coupleId, epoch, wrappingKey, senderId, recipientId) {
    requireDependencies();
    const stored = await root.CCSecureStorage.get(storageId(coupleId, epoch));
    if (!stored || stored.version !== VERSION || !Array.isArray(stored.rawKey) || stored.rawKey.length !== 32) {
      throw new Error("A chave desta época não está disponível neste aparelho.");
    }
    const rawKey = new Uint8Array(stored.rawKey);
    try {
      return await root.CCSecureRecords.wrapEpochKey(
        wrappingKey, rawKey, coupleId, epoch, senderId, recipientId
      );
    } finally {
      rawKey.fill(0);
      stored.rawKey.fill(0);
    }
  }

  async function acceptEnvelope(coupleId, epoch, wrappingKey, envelope, ownUserId, senderId) {
    requireDependencies();
    const id = storageId(coupleId, epoch);
    if (await root.CCSecureStorage.get(id) !== null) {
      throw new Error("Esta época já possui uma chave local. A importação foi bloqueada.");
    }
    const opened = await root.CCSecureRecords.unwrapEpochKey(
      wrappingKey, envelope, coupleId, epoch, ownUserId, senderId
    );
    try {
      return await save(coupleId, epoch, opened.rawKey);
    } finally {
      opened.rawKey.fill(0);
    }
  }

  root.CCSecureEpochVault = Object.freeze({
    save,
    create,
    load,
    wrapForMember,
    acceptEnvelope
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
