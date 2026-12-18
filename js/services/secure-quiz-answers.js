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

  function epochNumber(value) {
    if (!Number.isSafeInteger(value) || value < 1 || value > 2147483647) {
      throw new TypeError("Época criptográfica inválida.");
    }
    return value;
  }

  function answerContext(coupleId, quizId, responderId, epoch, keyId) {
    return "central-de-casal:quiz-answer:v1:" + uuid(coupleId, "Casal") + ":" +
      uuid(quizId, "Quiz") + ":" + uuid(responderId, "Respondente") + ":" +
      epochNumber(epoch) + ":" + uuid(keyId, "Chave da resposta");
  }

  function keyStorageId(coupleId, quizId, responderId, epoch, keyId) {
    return KEY_PREFIX + uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") +
      ":" + uuid(responderId, "Respondente") + ":" + epochNumber(epoch) +
      ":" + uuid(keyId, "Chave da resposta");
  }

  function newId() {
    if (!root.crypto || typeof root.crypto.randomUUID !== "function") {
      throw new Error("Este aparelho não oferece identificadores aleatórios seguros.");
    }
    return root.crypto.randomUUID().toLowerCase();
  }

  async function createPrivateAnswer(coupleId, quizId, responderId, epoch, answers) {
    requireServices();
    epoch = epochNumber(epoch);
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
        key, plaintext, answerContext(coupleId, quizId, responderId, epoch, keyId)
      );
      await root.CCSecureStorage.put(
        keyStorageId(coupleId, quizId, responderId, epoch, keyId),
        { version: VERSION, rawKey: Array.from(rawKey) }
      );
      return Object.freeze({
        version: VERSION,
        algorithm: "AES-GCM-256",
        epoch,
        key_id: keyId,
        iv: encrypted.iv,
        ciphertext: encrypted.ciphertext
      });
    } finally {
      rawKey.fill(0);
    }
  }

  async function loadAnswerKey(coupleId, quizId, responderId, epoch, keyId) {
    requireServices();
    const stored = await root.CCSecureStorage.get(
      keyStorageId(coupleId, quizId, responderId, epoch, keyId)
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

  function validateAnswerEnvelope(envelope, expectedEpoch) {
    expectedEpoch = epochNumber(expectedEpoch);
    if (!envelope || envelope.version !== VERSION || envelope.algorithm !== "AES-GCM-256" ||
        Object.keys(envelope).some(key => !["version", "algorithm", "epoch", "key_id", "iv", "ciphertext"].includes(key)) ||
        envelope.epoch !== expectedEpoch ||
        typeof envelope.iv !== "string" || !/^[A-Za-z0-9_-]{16}$/.test(envelope.iv) ||
        typeof envelope.ciphertext !== "string" ||
        envelope.ciphertext.length < 22 || envelope.ciphertext.length > 43700 ||
        !/^[A-Za-z0-9_-]+$/.test(envelope.ciphertext)) {
      throw new Error("Envelope de resposta inválido ou vinculado a outra época criptográfica.");
    }
    uuid(envelope.key_id, "Chave da resposta");
    return envelope;
  }

  async function openPrivateAnswer(coupleId, quizId, responderId, epoch, envelope) {
    epoch = epochNumber(epoch);
    validateAnswerEnvelope(envelope, epoch);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    const key = await loadAnswerKey(coupleId, quizId, responderId, epoch, keyId);
    const plaintext = await root.CCCrypto.decryptText(key, {
      version: VERSION, algorithm: "AES-GCM-256",
      iv: envelope.iv, ciphertext: envelope.ciphertext
    }, answerContext(coupleId, quizId, responderId, epoch, keyId));
    if (new TextEncoder().encode(plaintext).length > MAX_ANSWER_BYTES) {
      throw new RangeError("A resposta descriptografada excede o limite seguro.");
    }
    const answers = JSON.parse(plaintext);
    if (!answers || typeof answers !== "object" || Array.isArray(answers)) {
      throw new Error("As respostas descriptografadas possuem formato inválido.");
    }
    return answers;
  }

  async function shareAnswer(coupleId, quizId, responderId, creatorId, epoch, envelope, wrappingKey) {
    requireServices();
    epoch = epochNumber(epoch);
    validateAnswerEnvelope(envelope, epoch);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    const rawKeyRecord = await root.CCSecureStorage.get(
      keyStorageId(coupleId, quizId, responderId, epoch, keyId)
    );
    if (!rawKeyRecord || rawKeyRecord.version !== VERSION ||
        !Array.isArray(rawKeyRecord.rawKey) || rawKeyRecord.rawKey.length !== 32) {
      throw new Error("A chave privada desta resposta não está disponível para compartilhamento.");
    }
    const rawKey = new Uint8Array(rawKeyRecord.rawKey);
    try {
      const context = "cc:qas:v1:" +
        uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") + ":" +
        uuid(responderId, "Respondente") + ":" + uuid(creatorId, "Criador") +
        ":" + epoch + ":" + keyId;
      const payload = await root.CCCrypto.encryptText(
        wrappingKey, JSON.stringify(Array.from(rawKey)), context
      );
      return Object.freeze({
        version: VERSION,
        algorithm: "AES-GCM-256",
        epoch,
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

  async function openSharedAnswer(coupleId, quizId, responderId, creatorId, epoch, envelope, sharedKeyEnvelope, wrappingKey) {
    requireServices();
    epoch = epochNumber(epoch);
    validateAnswerEnvelope(envelope, epoch);
    const keyId = uuid(envelope.key_id, "Chave da resposta");
    if (!sharedKeyEnvelope || sharedKeyEnvelope.version !== VERSION ||
        sharedKeyEnvelope.algorithm !== "AES-GCM-256" ||
        sharedKeyEnvelope.epoch !== epoch ||
        sharedKeyEnvelope.key_id !== keyId ||
        sharedKeyEnvelope.sender_id !== uuid(responderId, "Respondente") ||
        sharedKeyEnvelope.recipient_id !== uuid(creatorId, "Criador")) {
      throw new Error("A chave compartilhada não corresponde ao respondente, criador ou época deste quiz.");
    }
    const context = "cc:qas:v1:" +
      uuid(coupleId, "Casal") + ":" + uuid(quizId, "Quiz") + ":" +
      uuid(responderId, "Respondente") + ":" + uuid(creatorId, "Criador") +
      ":" + epoch + ":" + keyId;
    const plaintextKey = await root.CCCrypto.decryptText(wrappingKey, sharedKeyEnvelope.payload, context);
    let bytes;
    try { bytes = JSON.parse(plaintextKey); }
    catch (error) { throw new Error("A chave compartilhada da resposta está corrompida."); }
    if (!Array.isArray(bytes) || bytes.length !== 32 ||
        bytes.some(value => !Number.isInteger(value) || value < 0 || value > 255)) {
      throw new Error("A chave compartilhada da resposta possui formato inválido.");
    }
    const rawKey = new Uint8Array(bytes);
    let key;
    try { key = await root.CCCrypto.importDataKey(rawKey); }
    finally { rawKey.fill(0); }
    const plaintext = await root.CCCrypto.decryptText(key, {
      version: VERSION, algorithm: "AES-GCM-256",
      iv: envelope.iv, ciphertext: envelope.ciphertext
    }, answerContext(coupleId, quizId, responderId, epoch, keyId));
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
