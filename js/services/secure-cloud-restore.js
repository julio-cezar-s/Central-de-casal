(function (root) {
  "use strict";

  function validUuid(value) {
    return typeof value === "string" &&
      /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
  }

  function requireServices() {
    if (!root.CCKeyVault || !root.CCSecureVault || !root.CCSecureStorage ||
        !root.CCEcdh || typeof root.CCEcdh.getPublicKeyFingerprint !== "function") {
      throw new Error("Os serviços de recuperação criptográfica não foram carregados.");
    }
  }

  async function restore(client, recoveryCode, newMasterPassword) {
    requireServices();
    if (!client || !client.auth || typeof client.from !== "function") {
      throw new TypeError("Conexão segura com o Supabase indisponível.");
    }
    if (root.CCSecureVault.hasVault()) {
      throw new Error("Este aparelho já possui um cofre. Não será sobrescrito.");
    }
    if (root.CCSecureStorage.isUnlocked()) {
      throw new Error("O armazenamento já está desbloqueado. Recarregue o aparelho antes de restaurar.");
    }

    const { data: authData, error: authError } = await client.auth.getUser();
    if (authError) throw authError;
    const user = authData && authData.user;
    if (!user || user.is_anonymous !== false ||
        !Array.isArray(user.identities) ||
        !user.identities.some(identity => identity.provider === "google")) {
      throw new Error("Entre com a mesma conta Google vinculada ao backup antes de restaurar.");
    }
    const userId = user.id;
    if (!validUuid(userId)) throw new Error("Identificador da conta inválido.");

    const { data: backup, error: backupError } = await client
      .from("user_crypto_private_keys")
      .select("user_id,vault,encrypted_private_key,key_version")
      .eq("user_id", userId)
      .maybeSingle();
    if (backupError) throw backupError;
    if (!backup || backup.user_id !== userId || backup.key_version !== 1 ||
        !backup.vault || !backup.encrypted_private_key) {
      throw new Error("Não foi encontrado um backup criptografado compatível para esta conta.");
    }

    const dataKey = await root.CCKeyVault.unlockWithRecovery(recoveryCode, backup.vault);
    const passwordEnvelope = await root.CCKeyVault.changeMasterPassword(dataKey, newMasterPassword);
    const newVault = root.CCKeyVault.replacePasswordEnvelope(backup.vault, passwordEnvelope);

    await root.CCSecureStorage.unlock(dataKey);
    let identitySaved = false;
    let vaultInstalled = false;
    try {
      const identity = await root.CCSecureStorage.decryptFromCloud(userId, backup.encrypted_private_key);
      if (!identity || identity.version !== 1 || identity.curve !== "P-256" ||
          identity.userId !== userId || !identity.privateKey || !identity.publicKey ||
          identity.privateKey.kty !== "EC" || identity.privateKey.crv !== "P-256" ||
          typeof identity.privateKey.d !== "string" ||
          identity.privateKey.x !== identity.publicKey.x ||
          identity.privateKey.y !== identity.publicKey.y) {
        throw new Error("A identidade privada recuperada está inválida ou pertence a outra conta.");
      }

      const fingerprint = await root.CCEcdh.getPublicKeyFingerprint(identity.publicKey, userId);
      if (fingerprint !== identity.fingerprint) {
        throw new Error("A impressão digital da identidade recuperada não confere. A restauração foi bloqueada.");
      }

      const { data: memberships, error: membershipError } = await client
        .from("couple_members")
        .select("couple_id")
        .eq("user_id", userId)
        .is("revoked_at", null)
        .limit(2);
      if (membershipError) throw membershipError;
      if (!Array.isArray(memberships) || memberships.length !== 1 ||
          !validUuid(memberships[0].couple_id)) {
        throw new Error("Não foi possível confirmar um único vínculo ativo do casal para validar a identidade.");
      }

      const { data: publicKeyRow, error: publicKeyError } = await client
        .from("couple_member_public_keys")
        .select("user_id,key_version,curve,public_key,fingerprint")
        .eq("couple_id", memberships[0].couple_id)
        .eq("user_id", userId)
        .maybeSingle();
      if (publicKeyError) throw publicKeyError;
      if (!publicKeyRow || publicKeyRow.key_version !== 1 ||
          publicKeyRow.curve !== "P-256" ||
          publicKeyRow.fingerprint !== fingerprint ||
          JSON.stringify(publicKeyRow.public_key) !== JSON.stringify(identity.publicKey)) {
        throw new Error("A chave pública do servidor não corresponde ao backup. Nenhum dado foi substituído.");
      }

      const localId = "ecdh-identity-private:v1:" + userId;
      if (await root.CCSecureStorage.get(localId) !== null) {
        throw new Error("Já existe uma identidade criptográfica local. A restauração não a substituirá.");
      }

      await root.CCSecureStorage.put(localId, {
        version: 1,
        userId,
        privateKey: identity.privateKey,
        publicKey: identity.publicKey,
        fingerprint
      });
      identitySaved = true;
      root.CCSecureVault.installRecoveredVault(newVault);
      vaultInstalled = true;
      return { restored: true, userId, fingerprint };
    } catch (error) {
      if (identitySaved && !vaultInstalled) {
        try { await root.CCSecureStorage.remove("ecdh-identity-private:v1:" + userId); } catch (cleanupError) {}
      }
      root.CCSecureVault.lock();
      throw error;
    }
  }

  root.CCSecureCloudVault = Object.freeze({
    publish: root.CCSecureCloudVault && root.CCSecureCloudVault.publish,
    restore
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
