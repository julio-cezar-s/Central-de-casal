(function (root) {
  "use strict";

  const VERSION = 1;
  const MAX_RECORD_BYTES = 262144;
  const CONTEXT_PREFIX = "central-de-casal:shared-record:v1:";

  function engine() {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    return root.CCCrypto;
  }

  function requireUuid(value, label) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError(label + " inválido.");
    }
    return value.toLowerCase();
  }

  function requireEpoch(value) {
    if (!Number.isSafeInteger(value) || value < 1) {
      throw new TypeError("Época criptográfica inválida.");
    }
    return value;
  }

  function context(coupleId, recordId, epoch) {
    return CONTEXT_PREFIX + requireUuid(coupleId, "Identificador do casal") + ":" +
      requireUuid(recordId, "Identificador do registro") + ":" + requireEpoch(epoch);
  }

  function createRecordId() {
    if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
      throw new Error("Este aparelho não oferece identificadores aleatórios seguros.");
    }
    return root.crypto.randomUUID().toLowerCase();
  }

  async function createEpochKey() {
    const crypto = engine();
    const rawKey = await crypto.generateDataKey();
    return { rawKey, key: await crypto.importDataKey(rawKey) };
  }

  function epochWrapContext(coupleId, epoch, senderId, recipientId) {
    const couple = requireUuid(coupleId, "Identificador do casal");
    const sender = requireUuid(senderId, "Identificador do remetente");
    const recipient = requireUuid(recipientId, "Identificador do destinatário");
    if (sender === recipient) throw new Error("O envelope de época exige duas identidades distintas.");
    return "central-de-casal:epoch-key:v1:" + couple + ":" + requireEpoch(epoch) +
      ":" + sender + ":" + recipient;
  }

  async function wrapEpochKey(wrappingKey, rawEpochKey, coupleId, epoch, senderId, recipientId) {
    const crypto = engine();
    if (!(rawEpochKey instanceof Uint8Array) || rawEpochKey.length !== 32) {
      throw new TypeError("A chave da época precisa ter 256 bits.");
    }
    const aad = epochWrapContext(coupleId, epoch, senderId, recipientId);
    const payload = await crypto.encryptText(wrappingKey, JSON.stringify(Array.from(rawEpochKey)), aad);
    return Object.freeze({
      version: VERSION,
      algorithm: "AES-GCM-256",
      epoch,
      sender_id: senderId.toLowerCase(),
      recipient_id: recipientId.toLowerCase(),
      payload
    });
  }

  async function unwrapEpochKey(wrappingKey, envelope, coupleId, expectedEpoch, ownUserId, expectedSenderId) {
    if (!envelope || envelope.version !== VERSION || envelope.algorithm !== "AES-GCM-256" ||
        envelope.epoch !== requireEpoch(expectedEpoch) ||
        envelope.recipient_id !== requireUuid(ownUserId, "Identificador do destinatário") ||
        envelope.sender_id !== requireUuid(expectedSenderId, "Identificador do remetente") ||
        Object.keys(envelope).some(key => !["version", "algorithm", "epoch", "sender_id", "recipient_id", "payload"].includes(key))) {
      throw new Error("Envelope da chave de época inválido ou destinado a outra identidade.");
    }
    const aad = epochWrapContext(coupleId, envelope.epoch, envelope.sender_id, envelope.recipient_id);
    const plaintext = await engine().decryptText(wrappingKey, envelope.payload, aad);
    let bytes;
    try { bytes = JSON.parse(plaintext); }
    catch (error) { throw new Error("Chave de época descriptografada inválida."); }
    if (!Array.isArray(bytes) || bytes.length !== 32 ||
        bytes.some(value => !Number.isInteger(value) || value < 0 || value > 255)) {
      throw new Error("Chave de época descriptografada possui tamanho inválido.");
    }
    const rawKey = new Uint8Array(bytes);
    return { rawKey, key: await engine().importDataKey(rawKey) };
  }

  async function sealRecord(dataKey, coupleId, epoch, record) {
    const crypto = engine();
    const id = createRecordId();
    const aad = context(coupleId, id, epoch);
    const plaintext = JSON.stringify(record);
    if (typeof plaintext !== "string" || new TextEncoder().encode(plaintext).length > MAX_RECORD_BYTES) {
      throw new RangeError("O registro excede o limite seguro de tamanho.");
    }
    const encrypted = await crypto.encryptText(dataKey, plaintext, aad);
    return Object.freeze({
      record_type: "sealed",
      record_key: id,
      data: Object.freeze({
        version: VERSION,
        algorithm: "AES-GCM-256",
        epoch,
        iv: encrypted.iv,
        ciphertext: encrypted.ciphertext
      })
    });
  }

  async function openRecord(dataKey, coupleId, remoteRecord) {
    const crypto = engine();
    if (!remoteRecord || remoteRecord.record_type !== "sealed") {
      throw new Error("Tipo remoto de registro criptografado inválido.");
    }
    const id = requireUuid(remoteRecord.record_key, "Identificador remoto");
    const envelope = remoteRecord.data;
    if (!envelope || envelope.version !== VERSION ||
        envelope.algorithm !== "AES-GCM-256" ||
        !Number.isSafeInteger(envelope.epoch) || envelope.epoch < 1 ||
        typeof envelope.iv !== "string" || typeof envelope.ciphertext !== "string" ||
        Object.keys(envelope).some(key => !["version", "algorithm", "epoch", "iv", "ciphertext"].includes(key))) {
      throw new Error("Envelope remoto inválido ou incompatível.");
    }
    const aad = context(coupleId, id, envelope.epoch);
    const plaintext = await crypto.decryptText(dataKey, {
      version: VERSION,
      algorithm: "AES-GCM-256",
      iv: envelope.iv,
      ciphertext: envelope.ciphertext
    }, aad);
    if (new TextEncoder().encode(plaintext).length > MAX_RECORD_BYTES) {
      throw new RangeError("O registro descriptografado excede o limite seguro.");
    }
    let record;
    try { record = JSON.parse(plaintext); }
    catch (error) { throw new Error("O conteúdo descriptografado não é JSON válido."); }
    if (!record || typeof record !== "object" || Array.isArray(record)) {
      throw new Error("O conteúdo descriptografado possui formato inválido.");
    }
    return { recordId: id, epoch: envelope.epoch, record };
  }

  root.CCSecureRecords = Object.freeze({
    version: VERSION,
    maxRecordBytes: MAX_RECORD_BYTES,
    createEpochKey,
    wrapEpochKey,
    unwrapEpochKey,
    sealRecord,
    openRecord
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
