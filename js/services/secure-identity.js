(function (root) {
  "use strict";

  function requireServices() {
    if (!root.CCEcdh || !root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de configurar a criptografia do casal.");
    }
  }

  function requireUuid(value, label) {
    if (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value)) {
      throw new TypeError(label + " inválido.");
    }
    return value.toLowerCase();
  }

  function requireClient(client) {
    if (!client || typeof client.from !== "function") {
      throw new TypeError("Conexão segura com o servidor indisponível.");
    }
    return client;
  }

  async function activeMembership(client, coupleId, userId) {
    const { data, error } = await client.from("couple_members")
      .select("couple_id,user_id")
      .eq("couple_id", coupleId)
      .eq("user_id", userId)
      .is("revoked_at", null)
      .maybeSingle();
    if (error) throw error;
    if (!data) throw new Error("Somente participantes ativos podem cadastrar chaves criptográficas.");
    return data;
  }

  async function ownPublishedKey(client, coupleId, userId) {
    const { data, error } = await client.from("couple_member_public_keys")
      .select("couple_id,user_id,key_version,curve,public_key,fingerprint")
      .eq("couple_id", coupleId)
      .eq("user_id", userId)
      .maybeSingle();
    if (error) throw error;
    return data || null;
  }

  function matchesLocal(remote, local, coupleId, userId) {
    return !!remote &&
      remote.couple_id === coupleId &&
      remote.user_id === userId &&
      remote.key_version === 1 &&
      remote.curve === "P-256" &&
      remote.fingerprint === local.fingerprint &&
      JSON.stringify(remote.public_key) === JSON.stringify(local.publicKey);
  }

  async function registerCurrentDevice(clientInput, coupleInput, userInput) {
    requireServices();
    const client = requireClient(clientInput);
    const coupleId = requireUuid(coupleInput, "Identificador do casal");
    const userId = requireUuid(userInput, "Identificador da conta");
    await activeMembership(client, coupleId, userId);

    let local;
    try {
      local = await root.CCEcdh.getIdentityPublicKeyFromSecureStorage(userId);
    } catch (error) {
      if (!/não foi encontrada ou está inválida/.test(error.message || "")) throw error;
      local = await root.CCEcdh.createIdentityKeyPairInSecureStorage(userId);
    }

    let remote = await ownPublishedKey(client, coupleId, userId);
    if (remote) {
      if (!matchesLocal(remote, local, coupleId, userId)) {
        throw new Error("A chave publicada não corresponde à identidade protegida deste aparelho. Nenhuma chave foi substituída.");
      }
      return { registered: true, alreadyRegistered: true, fingerprint: local.fingerprint };
    }

    const { error: insertError } = await client.from("couple_member_public_keys").insert({
      couple_id: coupleId,
      user_id: userId,
      key_version: 1,
      curve: "P-256",
      public_key: local.publicKey,
      fingerprint: local.fingerprint
    });
    if (insertError) {
      // Uma segunda aba pode ter vencido a corrida de INSERT. Só aceitamos
      // a linha se ela for exatamente a chave que este aparelho já protege.
      remote = await ownPublishedKey(client, coupleId, userId);
      if (!matchesLocal(remote, local, coupleId, userId)) throw insertError;
      return { registered: true, alreadyRegistered: true, fingerprint: local.fingerprint };
    }
    return { registered: true, alreadyRegistered: false, fingerprint: local.fingerprint };
  }

  async function getPartnerPublicKey(clientInput, coupleInput, userInput) {
    const client = requireClient(clientInput);
    const coupleId = requireUuid(coupleInput, "Identificador do casal");
    const userId = requireUuid(userInput, "Identificador da conta");
    await activeMembership(client, coupleId, userId);

    const { data: members, error: membersError } = await client.from("couple_members")
      .select("user_id")
      .eq("couple_id", coupleId)
      .is("revoked_at", null)
      .neq("user_id", userId)
      .limit(2);
    if (membersError) throw membersError;
    if (!Array.isArray(members) || members.length !== 1) {
      throw new Error("É necessário existir exatamente outra pessoa ativa no espaço do casal.");
    }
    const partnerId = members[0].user_id;
    const { data, error } = await client.from("couple_member_public_keys")
      .select("user_id,key_version,curve,public_key,fingerprint")
      .eq("couple_id", coupleId)
      .eq("user_id", partnerId)
      .maybeSingle();
    if (error) throw error;
    if (!data || data.key_version !== 1 || data.curve !== "P-256" ||
        typeof data.fingerprint !== "string" || !/^[A-F0-9]{64}$/.test(data.fingerprint)) {
      throw new Error("A outra pessoa ainda não cadastrou uma chave criptográfica válida.");
    }
    const fingerprint = await root.CCEcdh.getPublicKeyFingerprint(data.public_key, partnerId);
    if (fingerprint !== data.fingerprint) {
      throw new Error("A chave pública recebida não confere com sua impressão digital. A troca foi bloqueada.");
    }
    return Object.freeze({
      userId: partnerId,
      publicKey: data.public_key,
      fingerprint: data.fingerprint
    });
  }

  async function deriveConfirmedCoupleKey(client, coupleId, userId, expectedFingerprint) {
    requireServices();
    const partner = await getPartnerPublicKey(client, coupleId, userId);
    if (typeof expectedFingerprint !== "string" || expectedFingerprint !== partner.fingerprint) {
      throw new Error("A impressão digital precisa ser conferida com a outra pessoa por um canal independente antes de continuar.");
    }
    const own = await root.CCEcdh.getIdentityPublicKeyFromSecureStorage(userId);
    const privateKey = await root.CCEcdh.unlockIdentityPrivateKeyFromSecureStorage(userId);
    return root.CCEcdh.deriveCoupleKey(
      privateKey,
      own.publicKey,
      partner.publicKey,
      userId,
      partner.userId,
      coupleId,
      expectedFingerprint
    );
  }

  root.CCSecureIdentity = Object.freeze({
    registerCurrentDevice,
    getPartnerPublicKey,
    deriveConfirmedCoupleKey
  });
}(typeof globalThis !== "undefined" ? globalThis : this));
