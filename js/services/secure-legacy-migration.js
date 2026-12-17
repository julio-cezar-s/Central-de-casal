(function (root) {
  "use strict";

  const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  const DEFAULT_PAGE_SIZE = 100;
  const MAX_BATCH = 50;

  function requireUuid(value, label) {
    if (typeof value !== "string" || !UUID.test(value)) throw new TypeError(label + " inválido.");
    return value.toLowerCase();
  }

  function requireReady() {
    if (!root.CCSecureVault || !root.CCSecureVault.isUnlocked() ||
        !root.CCSecureStorage || !root.CCSecureStorage.isUnlocked()) {
      throw new Error("Desbloqueie o cofre pessoal antes de migrar registros.");
    }
    if (!root.CCSecureSync || !root.CCSecureEpochVault) {
      throw new Error("Os serviços de sincronização criptografada não foram carregados.");
    }
  }

  function isLegacy(row) {
    return !!row && row.data && typeof row.data === "object" &&
      !Array.isArray(row.data) && !Object.prototype.hasOwnProperty.call(row.data, "ciphertext");
  }

  async function context(client, coupleId, epoch) {
    requireReady();
    if (!client || !client.auth || typeof client.auth.getUser !== "function") {
      throw new TypeError("Cliente Supabase inválido.");
    }
    const couple = requireUuid(coupleId, "Identificador do casal");
    if (!Number.isSafeInteger(epoch) || epoch < 1) throw new TypeError("Época criptográfica inválida.");
    const { data, error } = await client.auth.getUser();
    if (error) throw error;
    const userId = data && data.user && data.user.id;
    requireUuid(userId, "Identidade autenticada");
    const membership = await client.from("couple_members")
      .select("couple_id,user_id")
      .eq("couple_id", couple)
      .eq("user_id", userId)
      .is("revoked_at", null)
      .maybeSingle();
    if (membership.error) throw membership.error;
    if (!membership.data) throw new Error("Este usuário não possui vínculo ativo com o casal.");
    const epochKey = await root.CCSecureEpochVault.load(couple, epoch);
    if (!epochKey) throw new Error("A chave compartilhada desta época não está disponível neste aparelho.");
    return { coupleId: couple, userId, epoch };
  }

  async function fetchPage(client, coupleId, cursor, pageSize) {
    let query = client.from("couple_records")
      .select("id,couple_id,record_type,record_key,data,revision,deleted_at,updated_at")
      .eq("couple_id", coupleId)
      .order("id", { ascending: true })
      .limit(pageSize);
    if (cursor) query = query.gt("id", requireUuid(cursor, "Cursor da migração"));
    const { data, error } = await query;
    if (error) throw error;
    return Array.isArray(data) ? data : [];
  }

  async function preview(client, coupleId, epoch, options = {}) {
    const active = await context(client, coupleId, epoch);
    const pageSize = Math.max(1, Math.min(500, Number.isInteger(options.pageSize) ? options.pageSize : DEFAULT_PAGE_SIZE));
    const cursor = options.cursor ? requireUuid(options.cursor, "Cursor da migração") : null;
    const rows = await fetchPage(client, active.coupleId, cursor, pageSize);
    const legacy = rows.filter(isLegacy);
    return Object.freeze({
      scanned: rows.length,
      legacy: legacy.length,
      encrypted: rows.length - legacy.length,
      nextCursor: rows.length ? rows[rows.length - 1].id : cursor,
      complete: rows.length < pageSize
    });
  }

  async function migrateBatch(client, coupleId, epoch, options = {}) {
    const active = await context(client, coupleId, epoch);
    const pageSize = Math.max(1, Math.min(500, Number.isInteger(options.pageSize) ? options.pageSize : DEFAULT_PAGE_SIZE));
    const maxRecords = Math.max(1, Math.min(MAX_BATCH, Number.isInteger(options.maxRecords) ? options.maxRecords : 10));
    let cursor = options.cursor ? requireUuid(options.cursor, "Cursor da migração") : null;
    let scanned = 0;
    let migrated = 0;
    let complete = false;

    while (migrated < maxRecords && !complete) {
      const rows = await fetchPage(client, active.coupleId, cursor, pageSize);
      if (!rows.length) { complete = true; break; }
      for (const row of rows) {
        scanned++;
        cursor = requireUuid(row.id, "Identificador do registro");
        if (!isLegacy(row)) continue;
        if (row.couple_id !== active.coupleId || !UUID.test(row.id) ||
            !Number.isInteger(row.revision) || row.revision < 1 ||
            typeof row.record_type !== "string" || typeof row.record_key !== "string") {
          throw new Error("Um registro legado possui identidade ou revisão inválida. A migração foi interrompida.");
        }
        const sealed = await root.CCSecureSync.sealRecords(
          active.coupleId, active.epoch,
          [{ record_type: row.record_type, record_key: row.record_key, data: row.data }]
        );
        if (!Array.isArray(sealed) || sealed.length !== 1 ||
            sealed[0].record_type !== row.record_type ||
            !UUID.test(sealed[0].record_key) ||
            !sealed[0].data || typeof sealed[0].data !== "object") {
          throw new Error("O dispositivo não produziu um envelope válido. Nenhum registro foi enviado.");
        }
        const { data, error } = await client.rpc("migrate_legacy_couple_record", {
          p_record_id: row.id,
          p_expected_revision: row.revision,
          p_new_record_key: sealed[0].record_key,
          p_encrypted_data: sealed[0].data
        });
        if (error) throw error;
        const newRevision = Number(data);
        if (!Number.isInteger(newRevision) || newRevision !== row.revision + 1) {
          throw new Error("O servidor não confirmou a nova revisão esperada. Verifique o registro antes de tentar novamente.");
        }
        migrated++;
        if (migrated >= maxRecords) break;
      }
      if (rows.length < pageSize) complete = true;
    }

    return Object.freeze({ scanned, migrated, cursor, complete, remainingMayExist: !complete });
  }

  root.CCSecureLegacyMigration = Object.freeze({ preview, migrateBatch });
}(typeof globalThis !== "undefined" ? globalThis : this));
