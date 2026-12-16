(function (root) {
  "use strict";

  const FORMAT = "cc-e2ee-v1";
  const MAX_PLAINTEXT_BYTES = 1024 * 1024;

  function requireText(value, label) {
    if (typeof value !== "string" || !value.trim() || value.length > 200) {
      throw new TypeError(label + " inválido.");
    }
    return value;
  }

  function requireEpoch(value) {
    if (!Number.isSafeInteger(value) || value < 1) {
      throw new TypeError("Época criptográfica inválida.");
    }
    return value;
  }

  function context(namespace, coupleId, recordId, epoch) {
    const couple = requireText(coupleId, "Identificador do casal");
    const record = requireText(recordId, "Identificador do registro");
    const version = requireEpoch(epoch);
    const value = "central-de-casal:e2ee:" + namespace + ":" + couple + ":" + version + ":" + record;
    if (value.length > 200) throw new RangeError("Contexto criptográfico excede o limite permitido.");
    return value;
  }

  function encodeObject(value) {
    if (!value || typeof value !== "object" || Array.isArray(value)) {
      throw new TypeError("O conteúdo compartilhado precisa ser um objeto.");
    }
    const plaintext = JSON.stringify(value);
    if (typeof plaintext !== "string" || new TextEncoder().encode(plaintext).length > MAX_PLAINTEXT_BYTES) {
      throw new RangeError("O conteúdo compartilhado excede 1 MiB.");
    }
    return plaintext;
  }

  async function seal(namespace, key, coupleId, recordId, epoch, value) {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    const aad = context(namespace, coupleId, recordId, epoch);
    const encrypted = await root.CCCrypto.encryptText(key, encodeObject(value), aad);
    return Object.freeze({ format: FORMAT, epoch, payload: encrypted });
  }

  async function open(namespace, key, coupleId, recordId, expectedEpoch, envelope) {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    const epoch = requireEpoch(expectedEpoch);
    if (!envelope || envelope.format !== FORMAT || envelope.epoch !== epoch || !envelope.payload) {
      throw new Error("Envelope compartilhado inválido ou pertencente a outra época.");
    }
    const plaintext = await root.CCCrypto.decryptText(
      key,
      envelope.payload,
      context(namespace, coupleId, recordId, epoch)
    );
    if (new TextEncoder().encode(plaintext).length > MAX_PLAINTEXT_BYTES) {
      throw new RangeError("O conteúdo descriptografado excede 1 MiB.");
    }
    let value;
    try { value = JSON.parse(plaintext); }
    catch (error) { throw new Error("O conteúdo compartilhado descriptografado não é JSON válido."); }
    if (!value || typeof value !== "object" || Array.isArray(value)) {
      throw new Error("O conteúdo compartilhado descriptografado possui formato inválido.");
    }
    return value;
  }

  function createOpaqueId() {
    if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
      throw new Error("Não foi possível gerar um identificador aleatório seguro.");
    }
    return root.crypto.randomUUID();
  }

  root.CCSharedCrypto = Object.freeze({
    format: FORMAT,
    createOpaqueId,
    encryptRecord: (key, coupleId, recordId, epoch, value) =>
      seal("record", key, coupleId, recordId, epoch, value),
    decryptRecord: (key, coupleId, recordId, epoch, envelope) =>
      open("record", key, coupleId, recordId, epoch, envelope),
    encryptQuiz: (key, coupleId, quizId, epoch, value) =>
      seal("quiz", key, coupleId, quizId, epoch, value),
    decryptQuiz: (key, coupleId, quizId, epoch, envelope) =>
      open("quiz", key, coupleId, quizId, epoch, envelope)
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
