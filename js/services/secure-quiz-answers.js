(function (root) {
  "use strict";

  const VERSION = 1;
  const MAX_ANSWER_BYTES = 32768;
  const KEY_PREFIX = "quiz-answer-key:";

  function requireServices() {
    if (!root.CCCrypto || !root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de trabalhar com respostas privadas.");
    }
  }

  function uuid(value, label) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError(label + " inválido.");
    }
    return value.toLowerCase();
  }

  function answerContext(coupleId, quizId, responderId, keyId) {
    return "central-de-casal:quiz-answer:v1:" + uuid(coupleId, "Casal") + ":" +
      uuid(quizId, "Quiz") + ":" + uuid(responderId, "Respondente") + ":" +
      uuid(keyId, "Chave da resposta");
  }

  function keyStorageId(coupleId, quizId, responderId, keyId) {
    return KEY_PREFIX + uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") +
      ":" + uuid(responderId, "Respondente") + ":" + uuid(keyId, "Chave da resposta");
  }

  function newId() {
    if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
      throw new Error("Este aparelho não oferece identificadores aleatórios seguros.");
    }
    return root.crypto.randomUUID().toLowerCase();
  }

  async function createPrivateAnswer(coupleId, quizId, responderId, answers) {
    requireServices();
    if (!answers || typeof answers !== "object" || Array.isArray(answers)) {
      throw new TypeError("As respostas precisam estar em formato de objeto.");
    }
    const plaintext = JSON.stringify(answers);
    if (new TextEncoder().encode(plaintext).length > MAX_ANSWER_BYTES) {
      throw new RangeError("As respostas excedem o limite seguro de tamanho.");
    }
    const keyId = newId();
    const rawKey = await root.CCCrypto.generateDataKey();
    const key = await root.CCCrypto.importDataKey(rawKey);
    try {
      const encrypted = await root.CCCrypto.encryptText(
        key, plaintext, answerContext(coupleId, quizId, responderId, keyId)
      );
      await root.CCSecureStorage.put(
        keyStorageId(coupleId, quizId, responderId, keyId),
        { version: VERSION, rawKey: Array.from(rawKey) }
      );
      return Object.freeze({
        version: VERSION,
        algorithm: "AES-GCM-256",
        key_id: keyId,
        iv: encrypted.iv,
        ciphertext: encrypted.ciphertext,
        shared_key_envelope: null
      });
    } finally {
      rawKey.fill(0);
    }
  }

  async function loadAnswerKey(coupleId, quizId, responderId, keyId) {
    requireServices();
    const stored = await root.CCSecureStorage.get(
      keyStorageId(coupleId, quizId, responderId, keyId)
    );
    if (!stored || stored.version !== VERSION || !Array.isArray(stored.rawKey) ||
        stored.rawKey.length !== 32 ||
        stored.rawKey.some(value => !Number.isInteger(value) || value < 0 || value > 255)) {
      throw new Error("A chave privada desta resposta não está disponível neste aparelho.");
    }
    const rawKey = new Uint8Array(stored.rawKey);
    try { return await root.CCCrypto.importDataKey(rawKey); }
    finally {
      rawKey.fill(0);
      stored.rawKey.fill(0);
    }
  }

  function validateAnswerEnvelope(envelope) {
    if (!envelope || envelope.version !== VERSION || envelope.algorithm !== "AES-GCM-256" ||
        Object.keys(envelope).some(key => !["version", "algorithm", "key_id", "iv", "ciphertext", "shared_key_envelope"].includes(key)) ||
        typeof envelope.iv !== "string" || typeof envelope.ciphertext !== "string") {
      throw new Error("Envelope de resposta inválido.");
    }
    uuid(envelope.key_id, "Chave da resposta");
    return envelope;
  }

  async function openPrivateAnswer(coupleId, quizId, responderId, envelope) {
    validateAnswerEnvelope(envelope);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    const key = await loadAnswerKey(coupleId, quizId, responderId, keyId);
    const plaintext = await root.CCCrypto.decryptText(key, {
      version: VERSION, algorithm: "AES-GCM-256",
      iv: envelope.iv, ciphertext: envelope.ciphertext
    }, answerContext(coupleId, quizId, responderId, keyId));
    if (new TextEncoder().encode(plaintext).length > MAX_ANSWER_BYTES) {
      throw new RangeError("A resposta descriptografada excede o limite seguro.");
    }
    const answers = JSON.parse(plaintext);
    if (!answers || typeof answers !== "object" || Array.isArray(answers)) {
      throw new Error("As respostas descriptografadas possuem formato inválido.");
    }
    return answers;
  }

  async function shareAnswer(coupleId, quizId, responderId, creatorId, envelope, wrappingKey) {
    requireServices();
    validateAnswerEnvelope(envelope);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    const rawKeyRecord = await root.CCSecureStorage.get(
      keyStorageId(coupleId, quizId, responderId, keyId)
    );
    if (!rawKeyRecord || rawKeyRecord.version !== VERSION ||
        !Array.isArray(rawKeyRecord.rawKey) || rawKeyRecord.rawKey.length !== 32) {
      throw new Error("A chave privada desta resposta não está disponível para compartilhamento.");
    }
    const rawKey = new Uint8Array(rawKeyRecord.rawKey);
    try {
      const context = "central-de-casal:quiz-answer-share:v1:" +
        uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") + ":" +
        uuid(responderId, "Respondente") + ":" + uuid(creatorId, "Criador") + ":" + keyId;
      const payload = await root.CCCrypto.encryptText(
        wrappingKey, JSON.stringify(Array.from(rawKey)), context
      );
      return Object.freeze({
        version: VERSION,
        algorithm: "AES-GCM-256",
        key_id: keyId,
        sender_id: uuid(responderId, "Respondente"),
        recipient_id: uuid(creatorId, "Criador"),
        payload
      });
    } finally {
      rawKey.fill(0);
      rawKeyRecord.rawKey.fill(0);
    }
  }

  async function openSharedAnswer(coupleId, quizId, responderId, creatorId, envelope, sharedKeyEnvelope, wrappingKey) {
    requireServices();
    validateAnswerEnvelope(envelope);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    if (!sharedKeyEnvelope || sharedKeyEnvelope.version !== VERSION ||
        sharedKeyEnvelope.algorithm !== "AES-GCM-256" ||
        sharedKeyEnvelope.key_id !== keyId ||
        sharedKeyEnvelope.sender_id !== uuid(responderId, "Respondente") ||
        sharedKeyEnvelope.recipient_id !== uuid(creatorId, "Criador")) {
      throw new Error("A chave compartilhada não corresponde ao respondente ou criador deste quiz.");
    }
    const context = "central-de-casal:quiz-answer-share:v1:" +
      uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") + ":" +
      uuid(responderId, "Respondente") + ":" + uuid(creatorId, "Criador") + ":" + keyId;
    const plaintextKey = await root.CCCrypto.decryptText(wrappingKey, sharedKeyEnvelope.payload, context);
    let bytes;
    try { bytes = JSON.parse(plaintextKey); }
    catch (error) { throw new Error("A chave compartilhada da resposta está corrompida."); }
    if (!Array.isArray(bytes) || bytes.length !== 32 ||
        bytes.some(value => !Number.isInteger(value) || value < 0 || value > 255)) {
      throw new Error("A chave compartilhada da resposta possui formato inválido.");
    }
    const rawKey = new Uint8Array(bytes);
    const key = await root.CCCrypto.importDataKey(rawKey);
    rawKey.fill(0);
    const plaintext = await root.CCCrypto.decryptText(key, {
      version: VERSION, algorithm: "AES-GCM-256",
      iv: envelope.iv, ciphertext: envelope.ciphertext
    }, answerContext(coupleId, quizId, responderId, keyId));
    if (new TextEncoder().encode(plaintext).length > MAX_ANSWER_BYTES) {
      throw new RangeError("As respostas compartilhadas excedem o limite seguro.");
    }
    const answers = JSON.parse(plaintext);
    if (!answers || typeof answers !== "object" || Array.isArray(answers)) {
      throw new Error("As respostas compartilhadas possuem formato inválido.");
    }
    return answers;
  }

  root.CCSecureQuizAnswers = Object.freeze({
    version: VERSION,
    createPrivateAnswer,
    openPrivateAnswer,
    shareAnswer,
    openSharedAnswer
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
