import { createSupabaseContext } from "npm:@supabase/server";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Content-Type": "application/json; charset=utf-8",
  "Cache-Control": "no-store",
};

function reply(status: number, body: Record<string, unknown>) {
  return new Response(JSON.stringify(body), { status, headers: corsHeaders });
}

function hex(bytes: Uint8Array) {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256(value: string) {
  const bytes = new TextEncoder().encode(value);
  return hex(new Uint8Array(await crypto.subtle.digest("SHA-256", bytes)));
}

function randomToken() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replaceAll("=", "");
}

function randomCode() {
  const bytes = crypto.getRandomValues(new Uint32Array(1));
  return String(bytes[0] % 100_000_000).padStart(8, "0");
}

function validUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

  const { data: ctx, error: authError } = await createSupabaseContext(req, { auth: "user" });
  if (authError || !ctx?.userClaims?.id || !ctx.supabaseAdmin) {
    return reply(authError?.status ?? 401, { error: "unauthorized" });
  }

  const userId = ctx.userClaims.id;
  const admin = ctx.supabaseAdmin;

  let body: Record<string, unknown>;
  try {
    const raw = await req.text();
    if (raw.length > 4096) return reply(413, { error: "payload_too_large" });
    body = JSON.parse(raw);
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return reply(400, { error: "invalid_request" });
    }
  } catch {
    return reply(400, { error: "invalid_json" });
  }

  const action = body.action;

  if (action === "set_device_name") {
    const name = typeof body.name === "string" ? body.name.trim() : "";
    if (!name || name.length > 32 || /[\u0000-\u001f\u007f]/.test(name)) return reply(400, { error: "invalid_device_name" });
    const { data: member, error: memberError } = await admin.from("couple_members").select("couple_id").eq("user_id", userId).is("revoked_at", null).maybeSingle();
    if (memberError) return reply(503, { error: "membership_check_failed" });
    if (!member) return reply(403, { error: "not_linked" });
    const { data: account, error: accountError } = await admin.auth.admin.getUserById(userId);
    if (accountError || !account?.user) return reply(503, { error: "device_name_unavailable" });
    const metadata = account.user.app_metadata ?? {};
    const { error: updateError } = await admin.auth.admin.updateUserById(userId, { app_metadata: { ...metadata, device_label: name } });
    if (updateError) return reply(503, { error: "device_name_save_failed" });
    return reply(200, { saved: true });
  }

  if (action === "get_device_names") {
    const { data: currentMember, error: currentError } = await admin.from("couple_members").select("couple_id").eq("user_id", userId).is("revoked_at", null).maybeSingle();
    if (currentError) return reply(503, { error: "membership_check_failed" });
    if (!currentMember) return reply(403, { error: "not_linked" });
    const { data: members, error: membersError } = await admin.from("couple_members").select("user_id,slot,member_role").eq("couple_id", currentMember.couple_id).is("revoked_at", null).order("slot", { ascending: true });
    if (membersError) return reply(503, { error: "device_names_unavailable" });
    const devices = [];
    for (const member of members ?? []) {
      const { data: account, error: accountError } = await admin.auth.admin.getUserById(member.user_id);
      if (accountError || !account?.user) return reply(503, { error: "device_names_unavailable" });
      const label = account.user.app_metadata?.device_label;
      devices.push({ slot: member.slot, role: member.member_role, name: typeof label === "string" && label.trim() ? label.trim().slice(0, 32) : member.slot === 1 ? "Aparelho responsável" : "Aparelho participante", is_current: member.user_id === userId });
    }
    return reply(200, { devices });
  }
  if (action === "create_invite") {
    const { data: member, error: memberError } = await admin
      .from("couple_members")
      .select("couple_id")
      .eq("user_id", userId)
      .eq("slot", 1)
      .eq("member_role", "owner")
      .is("revoked_at", null)
      .maybeSingle();

    if (memberError || !member) return reply(403, { error: "owner_membership_required" });

    const { data: couple, error: coupleError } = await admin
      .from("couples")
      .select("status")
      .eq("id", member.couple_id)
      .maybeSingle();

    if (coupleError || !couple || couple.status !== "active") {
      return reply(409, { error: "couple_unavailable" });
    }

    const { data: secondMember, error: secondMemberError } = await admin
      .from("couple_members")
      .select("user_id")
      .eq("couple_id", member.couple_id)
      .eq("slot", 2)
      .is("revoked_at", null)
      .maybeSingle();

    if (secondMemberError) return reply(503, { error: "membership_check_failed" });
    if (secondMember) return reply(409, { error: "couple_full" });

    const { data: inviteAllowed, error: inviteLimitError } = await admin.rpc(
      "register_couple_invite_creation",
      { p_user_id: userId },
    );
    if (inviteLimitError) {
      return reply(503, { error: "invite_rate_limit_unavailable" });
    }
    if (inviteAllowed !== true) {
      return reply(429, { error: "too_many_invite_creations" });
    }

    const token = randomToken();
    const code = randomCode();
    const expiresAt = new Date(Date.now() + 30 * 60 * 1000).toISOString();

    const { data: invite, error: insertError } = await admin
      .from("couple_invites")
      .insert({
        couple_id: member.couple_id,
        created_by: userId,
        token_hash: await sha256(token),
        code_hash: await sha256(code),
        expires_at: expiresAt,
      })
      .select("id,expires_at")
      .single();

    if (insertError || !invite) return reply(500, { error: "invite_creation_failed" });

    return reply(201, {
      invite_id: invite.id,
      token,
      code,
      expires_at: invite.expires_at,
      expires_in_seconds: 1800,
    });
  }

  if (action === "request_join") {
    const token = typeof body.token === "string" ? body.token.trim() : "";
    const code = typeof body.code === "string" ? body.code.replace(/\s+/g, "") : "";
    if ((token.length === 0) === (code.length === 0) ||
        (token && (token.length < 32 || token.length > 128)) ||
        (code && !/^\d{8}$/.test(code))) {
      return reply(400, { error: "invalid_invite_input" });
    }

    const { data: allowed, error: limitError } = await admin.rpc(
      "register_couple_invite_attempt",
      { p_user_id: userId },
    );
    if (limitError) return reply(503, { error: "rate_limit_unavailable" });
    if (allowed !== true) return reply(429, { error: "too_many_attempts" });

    const hash = await sha256(token || code);
    const lookup = admin.from("couple_invites").select(
      "id,couple_id,created_by,expires_at,consumed_at,canceled_at",
    );
    const { data: invite, error: inviteError } = token
      ? await lookup.eq("token_hash", hash).maybeSingle()
      : await lookup.eq("code_hash", hash).maybeSingle();

    if (inviteError || !invite || invite.expires_at <= new Date().toISOString() ||
        invite.consumed_at || invite.canceled_at || invite.created_by === userId) {
      return reply(404, { error: "invite_unavailable" });
    }

    const { data: requestId, error: createRequestError } = await admin.rpc(
      "create_couple_invite_request",
      { p_invite_id: invite.id, p_requester_id: userId },
    );

    if (createRequestError || !requestId) {
      const status = createRequestError?.code === "23505" ? 409
        : createRequestError?.code === "P0002" ? 404 : 503;
      return reply(status, {
        error: status === 404 ? "invite_unavailable"
          : status === 409 ? "identity_already_linked_or_request_processed"
          : "request_not_created",
      });
    }

    return reply(201, { status: "pending", request_id: requestId });
  }

  if (action === "list_requests") {
    const { data: member, error: memberError } = await admin
      .from("couple_members")
      .select("couple_id")
      .eq("user_id", userId)
      .eq("slot", 1)
      .eq("member_role", "owner")
      .is("revoked_at", null)
      .maybeSingle();

    if (memberError || !member) return reply(403, { error: "owner_membership_required" });

    const { data: invites, error: invitesError } = await admin
      .from("couple_invites")
      .select("id")
      .eq("couple_id", member.couple_id)
      .eq("created_by", userId)
      .is("consumed_at", null)
      .is("canceled_at", null)
      .gt("expires_at", new Date().toISOString());

    if (invitesError) return reply(503, { error: "requests_unavailable" });
    const inviteIds = (invites ?? []).map((item: { id: string }) => item.id);
    if (inviteIds.length === 0) return reply(200, { requests: [] });

    const { data: requests, error: requestsError } = await admin
      .from("couple_invite_requests")
      .select("id,invite_id,requester_id,status,requested_at")
      .in("invite_id", inviteIds)
      .eq("status", "pending")
      .order("requested_at", { ascending: true });

    if (requestsError) return reply(503, { error: "requests_unavailable" });
    return reply(200, { requests: requests ?? [] });
  }

  if (action === "check_request") {
    if (!validUuid(body.request_id)) return reply(400, { error: "invalid_request" });

    const { data: request, error: requestError } = await admin
      .from("couple_invite_requests")
      .select("status")
      .eq("id", body.request_id)
      .eq("requester_id", userId)
      .maybeSingle();

    if (requestError) return reply(503, { error: "request_status_unavailable" });
    if (!request) return reply(404, { error: "request_unavailable" });

    if (request.status === "approved") {
      const { data: membership, error: membershipError } = await admin
        .from("couple_members")
        .select("couple_id")
        .eq("user_id", userId)
        .is("revoked_at", null)
        .maybeSingle();

      if (membershipError) return reply(503, { error: "membership_check_failed" });
      if (membership) return reply(200, { status: "approved", couple_id: membership.couple_id });
    }

    return reply(200, { status: request.status });
  }

  if (action === "review_request") {
    if (!validUuid(body.request_id) || typeof body.approve !== "boolean") {
      return reply(400, { error: "invalid_request" });
    }
    const { data, error } = await admin.rpc("review_couple_invite_request", {
      p_request_id: body.request_id,
      p_actor_id: userId,
      p_approve: body.approve,
    });
    if (error) {
      const status = error.code === "42501" ? 403
        : error.code === "P0002" ? 409
        : error.code === "23505" ? 409 : 500;
      return reply(status, { error: error.message || "review_failed" });
    }
    return reply(200, { result: data });
  }

  if (action === "leave_couple") {
    const { data, error } = await admin.rpc("leave_couple", {
      p_actor_id: userId,
    });
    if (error) {
      const status = error.code === "23514" ? 409
        : error.code === "P0002" ? 409
        : error.code === "42501" ? 403 : 500;
      return reply(status, { error: error.message || "leave_failed" });
    }
    return reply(200, { result: data });
  }

  if (action === "cancel_invite") {
    if (!validUuid(body.invite_id)) return reply(400, { error: "invalid_request" });
    const { data, error } = await admin.rpc("cancel_couple_invite", {
      p_invite_id: body.invite_id,
      p_actor_id: userId,
    });
    if (error) {
      const status = error.code === "42501" ? 403 : error.code === "P0002" ? 409 : 500;
      return reply(status, { error: error.message || "cancel_failed" });
    }
    return reply(200, { result: data });
  }

  return reply(400, { error: "unknown_action" });
});
