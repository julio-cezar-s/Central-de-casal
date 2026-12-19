#!/usr/bin/env bash
set -euo pipefail

QUIZ_ID="a8888888-8888-4888-8888-888888888888"
COUPLE_ID="a4444444-4444-4444-8444-444444444444"
RESPONDER_ID="a2222222-2222-4222-8222-222222222222"
CREATOR_ID="a1111111-1111-4111-8111-111111111111"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

psql_base=(psql -X -v ON_ERROR_STOP=1)

run_share() {
  local current_key_id="$1"
  local output status
  set +e
  output="$("${psql_base[@]}" 2>&1 <<SQL
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','$RESPONDER_ID',false);
select pg_catalog.pg_sleep(0.15);
select public.share_couple_quiz_answer(
  '$QUIZ_ID',
  pg_catalog.jsonb_build_object(
    'version',1,'algorithm','AES-GCM-256','epoch',1,
    'key_id','$current_key_id',
    'sender_id','$RESPONDER_ID','recipient_id','$CREATOR_ID',
    'payload',pg_catalog.jsonb_build_object(
      'version',1,'algorithm','AES-GCM-256',
      'iv','HHHHHHHHHHHHHHHH',
      'ciphertext','HHHHHHHHHHHHHHHHHHHHHH'
    )
  )
);
SQL
)"
  status=$?
  set -e
  if [[ "$status" -ne 0 ]] && ! grep -q "creator_key_envelope_invalid" <<<"$output"; then
    printf '%s\n' "$output"
    return "$status"
  fi
  printf '%s\n' "$output"
}

run_revoke() {
  "${psql_base[@]}" <<SQL
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','$RESPONDER_ID',false);
select pg_catalog.pg_sleep(0.15);
select public.revoke_couple_quiz_answer_share('$QUIZ_ID');
SQL
}

run_edit() {
  local next_key_id="$1"
  "${psql_base[@]}" <<SQL
set role authenticated;
select pg_catalog.set_config('request.jwt.claim.sub','$RESPONDER_ID',false);
select pg_catalog.pg_sleep(0.15);
select public.save_couple_quiz_answer(
  '$QUIZ_ID',
  pg_catalog.jsonb_build_object(
    'version',1,'algorithm','AES-GCM-256','epoch',1,
    'key_id','$next_key_id',
    'iv','FFFFFFFFFFFFFFFF',
    'ciphertext','FFFFFFFFFFFFFFFFFFFFFF'
  ),
  pg_catalog.jsonb_build_object(
    'version',1,'algorithm','AES-GCM-256','epoch',1,
    'key_id','$next_key_id',
    'sender_id','$RESPONDER_ID','recipient_id','$RESPONDER_ID',
    'payload',pg_catalog.jsonb_build_object(
      'version',1,'algorithm','AES-GCM-256',
      'iv','GGGGGGGGGGGGGGGG',
      'ciphertext','GGGGGGGGGGGGGGGGGGGGGG'
    )
  )
);
SQL
}

run_round() {
  local next_key_id="$1"
  local current_key_id
  current_key_id="$("${psql_base[@]}" -At -c "select answers_envelope->>'key_id' from public.couple_quiz_answers where quiz_id='$QUIZ_ID'")"
  [[ -n "$current_key_id" ]]

  run_share "$current_key_id" >"$TMP_DIR/share.log" 2>&1 &
  local share_pid=$!
  run_revoke >"$TMP_DIR/revoke.log" 2>&1 &
  local revoke_pid=$!
  run_edit "$next_key_id" >"$TMP_DIR/edit.log" 2>&1 &
  local edit_pid=$!

  wait "$share_pid"
  wait "$revoke_pid"
  wait "$edit_pid"

  local result
  result="$("${psql_base[@]}" -At -c "
    select case
      when a.answers_envelope->>'key_id' = '$next_key_id'
       and a.answers is null
       and a.shared_at is null
       and q.answers_shared_at is null
       and not exists (
         select 1 from public.couple_quiz_answer_key_envelopes k
         where k.quiz_id = '$QUIZ_ID' and k.envelope_type = 'creator'
       )
       and exists (
         select 1 from public.couple_quiz_answer_key_envelopes k
         where k.quiz_id = '$QUIZ_ID'
           and k.envelope_type = 'respondent'
           and k.recipient_user_id = '$RESPONDER_ID'
           and k.key_id = '$next_key_id'
       )
      then 'ok' else 'inconsistent' end
    from public.couple_quiz_answers a
    join public.couple_quizzes q
      on q.id = a.quiz_id and q.couple_id = a.couple_id
    where a.quiz_id = '$QUIZ_ID'
  ")"
  if [[ "$result" != "ok" ]]; then
    cat "$TMP_DIR/share.log" "$TMP_DIR/revoke.log" "$TMP_DIR/edit.log"
    echo "Inconsistencia apos operacoes concorrentes: $result" >&2
    return 1
  fi
}

run_round "d6666666-6666-4666-8666-666666666666"
run_round "e6666666-6666-4666-8666-666666666666"
run_round "f6666666-6666-4666-8666-666666666666"

echo "Concorrencia entre edicao, compartilhamento e revogacao: invariantes preservadas em 3 rodadas."
