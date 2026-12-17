(function (root) {
  "use strict";

  function validUuid(value) {
    return typeof value === "string" &&
      /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
  }

  function requireReady() {
    if (!root.CCSecureVault || !root.CCSecureVault.isUnlocked() ||
        !root.CCSecureStorage || !root.CCSecureStorage.isUnlocked() ||
        !root.CCEcdh || typeof root.CCEcdh.exportIdentityForCloud !== "function") {
      throw new Error("Desbloqueie o cofre e cadastre a identidade deste aparelho antes do backup.");
    }
  }

  async function publish(client, coupleId, userId) {
    requireReady();
    if (!client || !client.auth || typeof client.auth.getUser !== "function" ||
        typeof client.from !== "function") {
      throw new TypeError("Conexão segura com o Supabase indisponível.");
    }
    if (!validUuid(userId)) throw new TypeError("Identificador da conta inválido.");
    if (!validUuid(coupleId)) throw new TypeError("Identificador do casal inválido.");

    const { data: authData, error: authError } = await client.auth.getUser();
    if (authError) throw authError;
    const user = authData && authData.user;
    if (!user || user.id !== userId || user.is_anonymous !== false ||
        !Array.isArray(user.identities) || !user.identities.some(identity => identity.provider === "google")) {
      throw new Error("Vincule esta identidade a uma conta Google antes de enviar o backup criptografado.");
    }

    const localIdentity = await root.CCSecureStorage.get("ecdh-identity-private:v1:" + userId);
    if (!localIdentity || !localIdentity.fingerprint || !localIdentity.publicKey) {
      throw new Error("Cadastre a chave pública deste aparelho antes de criar o backup.");
    }
    const { data: publishedKey, error: publicKeyError } = await client
      .from("couple_member_public_keys")
      .select("user_id,key_version,curve,public_key,fingerprint")
      .eq("couple_id", coupleId)
      .eq("user_id", userId)
      .maybeSingle();
    if (publicKeyError) throw publicKeyError;
    if (!publishedKey || publishedKey.key_version !== 1 ||
        publishedKey.curve !== "P-256" ||
        publishedKey.fingerprint !== localIdentity.fingerprint ||
        JSON.stringify(publishedKey.public_key) !== JSON.stringify(localIdentity.publicKey)) {
      throw new Error("A chave pública deste aparelho ainda não está cadastrada corretamente no espaço do casal.");
    }

    const vault = root.CCSecureVault.exportForCloud();
    const encryptedPrivateKey = await root.CCEcdh.exportIdentityForCloud(userId);
    const { data: existing, error: readError } = await client
      .from("user_crypto_private_keys")
      .select("user_id,vault,encrypted_private_key,key_version")
      .eq("user_id", userId)
      .maybeSingle();
    if (readError) throw readError;

    if (!existing) {
      const { error } = await client.from("user_crypto_private_keys").insert({
        user_id: userId,
        vault,
        encrypted_private_key: encryptedPrivateKey,
        key_version: 1
      });
      if (error) throw error;
      return { saved: true, created: true };
    }

    if (existing.key_version !== 1 || !existing.encrypted_private_key) {
      throw new Error("O backup remoto possui uma versão incompatível. Nenhuma chave foi alterada.");
    }
    const remoteIdentity = await root.CCSecureStorage.decryptFromCloud(
      userId,
      existing.encrypted_private_key
    );
    const localStoredIdentity = await root.CCSecureStorage.get("ecdh-identity-private:v1:" + userId);
    if (!remoteIdentity || !localStoredIdentity ||
        remoteIdentity.userId !== userId ||
        remoteIdentity.fingerprint !== localStoredIdentity.fingerprint ||
        JSON.stringify(remoteIdentity.publicKey) !== JSON.stringify(localStoredIdentity.publicKey)) {
      throw new Error("A identidade criptográfica remota não corresponde a este aparelho. O backup foi bloqueado.");
    }

    const { data: updated, error: updateError } = await client
      .from("user_crypto_private_keys")
      .update({ vault })
      .eq("user_id", userId)
      .select("user_id")
      .maybeSingle();
    if (updateError) throw updateError;
    if (!updated) throw new Error("O servidor não confirmou a atualização do envelope do cofre.");
    return { saved: true, created: false };
  }

  root.CCSecureCloudVault = Object.freeze({ publish });
}(typeof globalThis !== "undefined" ? globalThis : this));
