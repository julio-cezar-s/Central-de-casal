(function (root) {
  "use strict";

  const VERSION = 1;
  const CURVE = "P-256";
  const PRIVATE_CONTEXT_PREFIX = "central-de-casal:ecdh-private:v1:";
  const HKDF_SALT_PREFIX = "central-de-casal:ecdh-salt:v1:";
  const HKDF_INFO_PREFIX = "central-de-casal:couple-key:v1:";

  function cryptoApi() {
    if (!root.crypto || !root.crypto.subtle) {
      throw new Error("Este navegador não oferece suporte à troca segura de chaves.");
    }
    return root.crypto;
  }

  function engine() {
    if (!root.CCCrypto) throw new Error("O motor criptográfico não foi carregado.");
    return root.CCCrypto;
  }

  function requireId(value, label) {
    if (typeof value !== "string" || !value.trim() || value.length > 200) {
      throw new TypeError(label + " inválido.");
    }
    return value;
  }

  function publicJwk(jwk) {
    if (!jwk || jwk.kty !== "EC" || jwk.crv !== CURVE ||
        typeof jwk.x !== "string" || typeof jwk.y !== "string") {
      throw new Error("Chave pública ECDH inválida ou incompatível.");
    }
    return { kty: "EC", crv: CURVE, x: jwk.x, y: jwk.y };
  }

  function encode(value) {
    return new TextEncoder().encode(value);
  }

  async function digest(value) {
    return new Uint8Array(await cryptoApi().subtle.digest("SHA-256", encode(value)));
  }

  async function getPublicKeyFingerprint(publicInput, userId) {
    const id = requireId(userId, "Identificador da conta");
    const key = publicJwk(publicInput);
    const hash = await digest("central-de-casal:ecdh-fingerprint:v1:" + id + ":" + JSON.stringify(key));
    return Array.from(hash, byte => byte.toString(16).padStart(2, "0")).join("").toUpperCase();
  }

  async function createIdentityKeyPair(userId, dataKey) {
    const id = requireId(userId, "Identificador da conta");
    const crypto = cryptoApi();
    const pair = await crypto.subtle.generateKey(
      { name: "ECDH", namedCurve: CURVE },
      true,
      ["deriveBits"]
    );
    const [privateJwk, exportedPublic] = await Promise.all([
      crypto.subtle.exportKey("jwk", pair.privateKey),
      crypto.subtle.exportKey("jwk", pair.publicKey)
    ]);
    const publicKey = publicJwk(exportedPublic);
    const privateJson = JSON.stringify({
      version: VERSION,
      userId: id,
      privateKey: privateJwk
    });
    const encryptedPrivateKey = await engine().encryptText(
      dataKey,
      privateJson,
      PRIVATE_CONTEXT_PREFIX + id
    );
    return Object.freeze({
      version: VERSION,
      curve: CURVE,
      userId: id,
      publicKey,
      encryptedPrivateKey
    });
  }

  async function unlockIdentityPrivateKey(dataKey, stored, userId) {
    const id = requireId(userId, "Identificador da conta");
    if (!stored || stored.version !== VERSION || stored.curve !== CURVE ||
        stored.userId !== id || !stored.encryptedPrivateKey) {
      throw new Error("Chave privada protegida inválida ou pertencente a outra conta.");
    }
    const json = await engine().decryptText(
      dataKey,
      stored.encryptedPrivateKey,
      PRIVATE_CONTEXT_PREFIX + id
    );
    let decoded;
    try {
      decoded = JSON.parse(json);
    } catch (error) {
      throw new Error("Chave privada protegida está corrompida.");
    }
    const jwk = decoded && decoded.privateKey;
    if (!decoded || decoded.version !== VERSION || decoded.userId !== id ||
        !jwk || jwk.kty !== "EC" || jwk.crv !== CURVE ||
        typeof jwk.d !== "string" || typeof jwk.x !== "string" || typeof jwk.y !== "string") {
      throw new Error("Chave privada descriptografada inválida.");
    }
    return cryptoApi().subtle.importKey(
      "jwk",
      jwk,
      { name: "ECDH", namedCurve: CURVE },
      false,
      ["deriveBits"]
    );
  }

  function secureStorage() {
    if (!root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de acessar a identidade criptográfica.");
    }
    return root.CCSecureStorage;
  }

  function privateStorageId(userId) {
    return "ecdh-identity-private:v1:" + requireId(userId, "Identificador da conta");
  }

  async function createIdentityKeyPairInSecureStorage(userId) {
    const id = requireId(userId, "Identificador da conta");
    const storage = secureStorage();
    const existing = await storage.get(privateStorageId(id));
    if (existing !== null) throw new Error("Este aparelho já possui uma identidade criptográfica para esta conta.");
    const crypto = cryptoApi();
    const pair = await crypto.subtle.generateKey(
      { name: "ECDH", namedCurve: CURVE },
      true,
      ["deriveBits"]
    );
    const [privateJwk, exportedPublic] = await Promise.all([
      crypto.subtle.exportKey("jwk", pair.privateKey),
      crypto.subtle.exportKey("jwk", pair.publicKey)
    ]);
    const publicKey = publicJwk(exportedPublic);
    const fingerprint = await getPublicKeyFingerprint(publicKey, id);
    await storage.put(privateStorageId(id), {
      version: VERSION,
      userId: id,
      privateKey: privateJwk,
      publicKey,
      fingerprint
    });
    return Object.freeze({
      version: VERSION,
      curve: CURVE,
      userId: id,
      publicKey,
      fingerprint
    });
  }

  async function getIdentityPublicKeyFromSecureStorage(userId) {
    const id = requireId(userId, "Identificador da conta");
    const stored = await secureStorage().get(privateStorageId(id));
    if (!stored || stored.version !== VERSION || stored.userId !== id ||
        !stored.publicKey || !stored.fingerprint) {
      throw new Error("A chave pública desta identidade não foi encontrada ou está inválida.");
    }
    const publicKey = publicJwk(stored.publicKey);
    const fingerprint = await getPublicKeyFingerprint(publicKey, id);
    if (fingerprint !== stored.fingerprint) {
      throw new Error("A impressão digital local não confere. O cadastro foi bloqueado.");
    }
    return Object.freeze({ publicKey, fingerprint });
  }

  async function unlockIdentityPrivateKeyFromSecureStorage(userId) {
    const id = requireId(userId, "Identificador da conta");
    const stored = await secureStorage().get(privateStorageId(id));
    if (!stored || stored.version !== VERSION || stored.userId !== id ||
        !stored.privateKey || stored.privateKey.kty !== "EC" ||
        stored.privateKey.crv !== CURVE || typeof stored.privateKey.d !== "string") {
      throw new Error("A identidade criptográfica protegida não foi encontrada ou está inválida.");
    }
    return cryptoApi().subtle.importKey(
      "jwk",
      stored.privateKey,
      { name: "ECDH", namedCurve: CURVE },
      false,
      ["deriveBits"]
    );
  }

  async function exportIdentityForCloud(userId) {
    const id = requireId(userId, "Identificador da conta");
    const storage = secureStorage();
    if (typeof storage.encryptForCloud !== "function") {
      throw new Error("O armazenamento seguro não oferece exportação criptografada.");
    }
    const stored = await storage.get(privateStorageId(id));
    if (!stored || stored.version !== VERSION || stored.userId !== id ||
        !stored.privateKey || stored.privateKey.kty !== "EC" ||
        stored.privateKey.crv !== CURVE || typeof stored.privateKey.d !== "string") {
      throw new Error("A identidade privada deste aparelho não está pronta para backup.");
    }
    const publicKey = publicJwk(stored.publicKey);
    const fingerprint = await getPublicKeyFingerprint(publicKey, id);
    if (fingerprint !== stored.fingerprint) {
      throw new Error("A impressão digital local não confere. O backup foi bloqueado.");
    }
    return storage.encryptForCloud(id, {
      version: VERSION,
      curve: CURVE,
      userId: id,
      privateKey: stored.privateKey,
      publicKey,
      fingerprint
    });
  }

  async function assertKeyPairMatches(privateKey, ownPublic) {
    const crypto = cryptoApi();
    const probe = await crypto.subtle.generateKey(
      { name: "ECDH", namedCurve: CURVE },
      false,
      ["deriveBits"]
    );
    const ownKey = await crypto.subtle.importKey(
      "jwk",
      ownPublic,
      { name: "ECDH", namedCurve: CURVE },
      false,
      []
    );
    const [fromPrivate, fromPublic] = await Promise.all([
      crypto.subtle.deriveBits(
        { name: "ECDH", public: probe.publicKey },
        privateKey,
        256
      ),
      crypto.subtle.deriveBits(
        { name: "ECDH", public: ownKey },
        probe.privateKey,
        256
      )
    ]);
    const left = new Uint8Array(fromPrivate);
    const right = new Uint8Array(fromPublic);
    let difference = left.length ^ right.length;
    for (let i = 0; i < Math.min(left.length, right.length); i += 1) {
      difference |= left[i] ^ right[i];
    }
    left.fill(0);
    right.fill(0);
    if (difference !== 0) {
      throw new Error("A chave privada não corresponde à chave pública própria; o pareamento foi bloqueado.");
    }
  }

  async function deriveCoupleKey(privateKey, ownPublicInput, partnerPublicInput, ownUserId, partnerUserId, coupleId, expectedPartnerFingerprint) {
    const ownId = requireId(ownUserId, "Identificador da própria conta");
    const partnerId = requireId(partnerUserId, "Identificador da outra conta");
    const spaceId = requireId(coupleId, "Identificador do casal");
    if (ownId === partnerId) throw new Error("A troca de chaves exige duas contas diferentes.");

    const ownPublic = publicJwk(ownPublicInput);
    const partnerPublic = publicJwk(partnerPublicInput);
    await assertKeyPairMatches(privateKey, ownPublic);
    if (typeof expectedPartnerFingerprint !== "string" || !/^[A-F0-9]{64}$/.test(expectedPartnerFingerprint)) {
      throw new Error("Confirme a impressão digital da outra pessoa antes de derivar a chave compartilhada.");
    }
    const actualFingerprint = await getPublicKeyFingerprint(partnerPublic, partnerId);
    if (actualFingerprint !== expectedPartnerFingerprint) {
      throw new Error("A impressão digital da chave pública não confere. A troca foi bloqueada.");
    }
    const publicById = [
      { id: ownId, key: ownPublic },
      { id: partnerId, key: partnerPublic }
    ].sort((a, b) => a.id.localeCompare(b.id));

    const canonical = JSON.stringify({
      version: VERSION,
      coupleId: spaceId,
      participants: publicById
    });
    const salt = await digest(HKDF_SALT_PREFIX + spaceId);
    const info = encode(HKDF_INFO_PREFIX + canonical);

    const partnerKey = await cryptoApi().subtle.importKey(
      "jwk",
      partnerPublic,
      { name: "ECDH", namedCurve: CURVE },
      false,
      []
    );
    const sharedBits = new Uint8Array(await cryptoApi().subtle.deriveBits(
      { name: "ECDH", public: partnerKey },
      privateKey,
      256
    ));
    try {
      const hkdfMaterial = await cryptoApi().subtle.importKey("raw", sharedBits, "HKDF", false, ["deriveKey"]);
      return await cryptoApi().subtle.deriveKey(
        { name: "HKDF", hash: "SHA-256", salt, info },
        hkdfMaterial,
        { name: "AES-GCM", length: 256 },
        false,
        ["encrypt", "decrypt"]
      );
    } finally {
      sharedBits.fill(0);
    }
  }

  root.CCEcdh = Object.freeze({
    version: VERSION,
    curve: CURVE,
    createIdentityKeyPair,
    unlockIdentityPrivateKey,
    createIdentityKeyPairInSecureStorage,
    unlockIdentityPrivateKeyFromSecureStorage,
    getIdentityPublicKeyFromSecureStorage,
    exportIdentityForCloud,
    getPublicKeyFingerprint,
    deriveCoupleKey
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
