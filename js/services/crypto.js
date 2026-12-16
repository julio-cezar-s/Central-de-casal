(function (root) {
  "use strict";

  const VERSION = 1;
  const PBKDF2_ITERATIONS = 600000;
  const ENVELOPE_AAD = "central-de-casal:key-envelope:v1";
  const DATA_AAD_PREFIX = "central-de-casal:data:v1:";

  function webCrypto() {
    if (!root.crypto || !root.crypto.subtle || !root.crypto.getRandomValues) {
      throw new Error("Este navegador não oferece suporte à criptografia segura necessária.");
    }
    return root.crypto;
  }

  function toBytes(value) {
    if (value instanceof Uint8Array) return value;
    if (value instanceof ArrayBuffer) return new Uint8Array(value);
    throw new TypeError("Era esperado um conjunto de bytes.");
  }

  function toBase64Url(bytes) {
    const data = toBytes(bytes);
    let binary = "";
    for (let i = 0; i < data.length; i += 1) binary += String.fromCharCode(data[i]);
    return root.btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
  }

  function fromBase64Url(value) {
    if (typeof value !== "string" || !/^[A-Za-z0-9_-]+$/.test(value)) {
      throw new Error("Formato criptográfico inválido.");
    }
    const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
    const binary = root.atob(base64 + "=".repeat((4 - (base64.length % 4)) % 4));
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
    return bytes;
  }

  function randomBytes(length) {
    if (!Number.isInteger(length) || length < 1 || length > 65536) {
      throw new RangeError("Tamanho aleatório inválido.");
    }
    const bytes = new Uint8Array(length);
    webCrypto().getRandomValues(bytes);
    return bytes;
  }

  function requireSecret(secret) {
    if (typeof secret !== "string" || secret.length < 12) {
      throw new Error("A senha ou chave secreta precisa ter pelo menos 12 caracteres.");
    }
    return secret;
  }

  async function deriveWrappingKey(secret, salt, iterations) {
    requireSecret(secret);
    const count = iterations === undefined ? PBKDF2_ITERATIONS : iterations;
    if (!Number.isInteger(count) || count < PBKDF2_ITERATIONS || count > 2000000) {
      throw new RangeError("Parâmetro de derivação de chave inválido.");
    }
    const crypto = webCrypto();
    const material = await crypto.subtle.importKey(
      "raw",
      new TextEncoder().encode(secret),
      "PBKDF2",
      false,
      ["deriveKey"]
    );
    return crypto.subtle.deriveKey(
      { name: "PBKDF2", hash: "SHA-256", salt: toBytes(salt), iterations: count },
      material,
      { name: "AES-GCM", length: 256 },
      false,
      ["encrypt", "decrypt"]
    );
  }

  async function generateDataKey() {
    return randomBytes(32);
  }

  function isCryptoKey(value) {\n    return !!value && typeof value === "object" &&\n      typeof value.type === "string" && typeof value.extractable === "boolean" &&\n      value.algorithm && Array.isArray(value.usages);\n  }\n\n  async function importDataKey(rawKey) {
    const bytes = toBytes(rawKey);
    if (bytes.length !== 32) throw new Error("A chave de dados precisa ter 256 bits.");
    return webCrypto().subtle.importKey("raw", bytes, { name: "AES-GCM" }, false, ["encrypt", "decrypt"]);
  }

  async function createKeyEnvelope(secret, rawDataKey) {
    const raw = toBytes(rawDataKey);
    if (raw.length !== 32) throw new Error("A chave de dados precisa ter 256 bits.");
    const salt = randomBytes(16);
    const iv = randomBytes(12);
    const wrappingKey = await deriveWrappingKey(secret, salt);
    const ciphertext = await webCrypto().subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: new TextEncoder().encode(ENVELOPE_AAD), tagLength: 128 },
      wrappingKey,
      raw
    );
    return {
      version: VERSION,
      algorithm: "AES-GCM-256",
      kdf: "PBKDF2-SHA256",
      iterations: PBKDF2_ITERATIONS,
      salt: toBase64Url(salt),
      iv: toBase64Url(iv),
      ciphertext: toBase64Url(ciphertext)
    };
  }

  async function openKeyEnvelope(secret, envelope) {
    if (!envelope || envelope.version !== VERSION ||
        envelope.algorithm !== "AES-GCM-256" || envelope.kdf !== "PBKDF2-SHA256") {
      throw new Error("Envelope de chave incompatível ou inválido.");
    }
    const salt = fromBase64Url(envelope.salt);
    const iv = fromBase64Url(envelope.iv);
    const ciphertext = fromBase64Url(envelope.ciphertext);
    if (salt.length !== 16 || iv.length !== 12 || ciphertext.length !== 48) {
      throw new Error("Envelope de chave corrompido.");
    }
    const wrappingKey = await deriveWrappingKey(secret, salt, envelope.iterations);
    try {
      const raw = await webCrypto().subtle.decrypt(
        { name: "AES-GCM", iv, additionalData: new TextEncoder().encode(ENVELOPE_AAD), tagLength: 128 },
        wrappingKey,
        ciphertext
      );
      const key = new Uint8Array(raw);
      if (key.length !== 32) throw new Error("Chave de dados inválida.");
      return key;
    } catch (error) {
      throw new Error("Não foi possível desbloquear a chave. Confira a senha ou a chave de recuperação.");
    }
  }

  async function encryptText(dataKey, plaintext, context) {
    if (typeof plaintext !== "string" || typeof context !== "string" || !context.length || context.length > 200) {
      throw new TypeError("Conteúdo ou contexto de criptografia inválido.");
    }
    const key = isCryptoKey(dataKey) ? dataKey : await importDataKey(dataKey);
    const iv = randomBytes(12);
    const aad = new TextEncoder().encode(DATA_AAD_PREFIX + context);
    const ciphertext = await webCrypto().subtle.encrypt(
      { name: "AES-GCM", iv, additionalData: aad, tagLength: 128 },
      key,
      new TextEncoder().encode(plaintext)
    );
    return {
      version: VERSION,
      algorithm: "AES-GCM-256",
      iv: toBase64Url(iv),
      ciphertext: toBase64Url(ciphertext)
    };
  }

  async function decryptText(dataKey, payload, context) {
    if (!payload || payload.version !== VERSION || payload.algorithm !== "AES-GCM-256" ||
        typeof context !== "string" || !context.length || context.length > 200) {
      throw new Error("Conteúdo criptografado incompatível ou inválido.");
    }
    const iv = fromBase64Url(payload.iv);
    const ciphertext = fromBase64Url(payload.ciphertext);
    if (iv.length !== 12 || ciphertext.length < 16) throw new Error("Conteúdo criptografado corrompido.");
    const key = isCryptoKey(dataKey) ? dataKey : await importDataKey(dataKey);
    try {
      const plaintext = await webCrypto().subtle.decrypt(
        {
          name: "AES-GCM",
          iv,
          additionalData: new TextEncoder().encode(DATA_AAD_PREFIX + context),
          tagLength: 128
        },
        key,
        ciphertext
      );
      return new TextDecoder().decode(plaintext);
    } catch (error) {
      throw new Error("Falha na autenticação dos dados: chave, contexto ou conteúdo incorreto.");
    }
  }

  root.CCCrypto = Object.freeze({
    version: VERSION,
    kdfIterations: PBKDF2_ITERATIONS,
    randomBytes,
    generateDataKey,
    importDataKey,
    createKeyEnvelope,
    openKeyEnvelope,
    encryptText,
    decryptText
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
