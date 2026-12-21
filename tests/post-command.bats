#!/usr/bin/env bats
# curl is replaced by a fake that records what it was given. No request leaves the machine.

setup() {
  load "$BATS_PLUGIN_PATH/load.bash"

  export FAKE="$BATS_TEST_TMPDIR"
  mkdir -p "$FAKE/bin"
  cat > "$FAKE/bin/curl" <<'CURL'
#!/usr/bin/env bash
n=$(($(cat "$FAKE/count" 2>/dev/null || echo 0) + 1))
echo "$n" > "$FAKE/count"
printf '%s\n' "$@" > "$FAKE/args.$n"
cat > "$FAKE/stdin.$n"
out=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) out="$2"; shift ;;
    --data-raw) printf '%s' "$2" > "$FAKE/body.$n"; shift ;;
  esac
  shift
done
printf '%s' "$(cat "$FAKE/response.$n")" > "$out"
printf '%s' "$(cat "$FAKE/status.$n")"
CURL
  chmod +x "$FAKE/bin/curl"
  export PATH="$FAKE/bin:$PATH"

  export SUPABIRD_API_KEY="sb_live_FAKEKEYFORTESTS"
  export BUILDKITE_PLUGIN_SUPABIRD_TEXT="Release v1.0.0 is out"
  export BUILDKITE_COMMAND_EXIT_STATUS=0
  export SUPABIRD_POLL_SECONDS=0
  reply 1 201 '{"id":"d1"}'
}

reply() {
  printf '%s' "$2" > "$FAKE/status.$1"
  printf '%s' "$3" > "$FAKE/response.$1"
}

@test "saves a draft by default" {
  run "$PWD/hooks/post-command"

  assert_success
  assert_output --partial "Saved a draft in SupaBird (id d1)"
  grep -qx "https://api.supabird.io/v1/drafts" "$FAKE/args.1"
  run jq -c . "$FAKE/body.1"
  assert_output '{"text":"Release v1.0.0 is out"}'
}

@test "schedule: false still saves a draft" {
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULE=false
  run "$PWD/hooks/post-command"

  assert_success
  grep -qx "https://api.supabird.io/v1/drafts" "$FAKE/args.1"
}

@test "the key goes to curl on stdin, never as an argument" {
  run "$PWD/hooks/post-command"

  assert_success
  grep -q "Bearer sb_live_FAKEKEYFORTESTS" "$FAKE/stdin.1"
  run grep -c "FAKEKEY" "$FAKE/args.1"
  assert_output "0"
}

@test "never prints the key, also when traced" {
  run bash -x "$PWD/hooks/post-command"
  assert_success
  refute_output --partial "FAKEKEY"

  rm "$FAKE/count"
  run env SHELLOPTS=xtrace bash "$PWD/hooks/post-command"
  assert_success
  refute_output --partial "FAKEKEY"
}

@test "reads the key from the named variable" {
  unset SUPABIRD_API_KEY
  export MY_KEY="sb_live_OTHERFAKE"
  export BUILDKITE_PLUGIN_SUPABIRD_API_KEY_ENV=MY_KEY
  run "$PWD/hooks/post-command"

  assert_success
  grep -q "Bearer sb_live_OTHERFAKE" "$FAKE/stdin.1"
}

@test "a key pasted into api-key-env is not echoed" {
  export BUILDKITE_PLUGIN_SUPABIRD_API_KEY_ENV="sb_live_PASTEDKEY"
  run "$PWD/hooks/post-command"

  assert_failure
  refute_output --partial "PASTEDKEY"
  [ ! -e "$FAKE/count" ]
}

@test "fails without a key and sends nothing" {
  unset SUPABIRD_API_KEY
  run "$PWD/hooks/post-command"

  assert_failure
  assert_output --partial "SUPABIRD_API_KEY is empty"
  [ ! -e "$FAKE/count" ]
}

@test "schedules in the next slot when turned on" {
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULE=true
  export BUILDKITE_PLUGIN_SUPABIRD_NETWORKS_0=x
  export BUILDKITE_PLUGIN_SUPABIRD_NETWORKS_1=linkedin
  export BUILDKITE_PLUGIN_SUPABIRD_SOCIAL_SET=acme
  reply 1 201 '{"id":"p1","scheduled_at":"2030-01-01T09:00:00Z"}'
  run "$PWD/hooks/post-command"

  assert_success
  assert_output --partial "Scheduled in SupaBird (id p1, at 2030-01-01T09:00:00Z)"
  grep -qx "https://api.supabird.io/v1/posts" "$FAKE/args.1"
  run jq -c . "$FAKE/body.1"
  assert_output '{"text":"Release v1.0.0 is out","social_set":"acme","networks":["x","linkedin"],"next_slot":true}'
}

@test "schedules at a given time and never posts now" {
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULE=true
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULED_AT=2030-01-01T09:00:00Z
  run "$PWD/hooks/post-command"

  assert_success
  run jq -c '[.scheduled_at, .next_slot, .post_now]' "$FAKE/body.1"
  assert_output '["2030-01-01T09:00:00Z",null,null]'
}

@test "scheduled-at without schedule: true is refused" {
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULED_AT=2030-01-01T09:00:00Z
  run "$PWD/hooks/post-command"

  assert_failure
  [ ! -e "$FAKE/count" ]
}

@test "follows a 202 job until it completes" {
  export BUILDKITE_PLUGIN_SUPABIRD_SCHEDULE=true
  reply 1 202 '{"job_id":"j1"}'
  reply 2 200 '{"status":"completed","result":{"id":"p9"}}'
  run "$PWD/hooks/post-command"

  assert_success
  assert_output --partial "Scheduled in SupaBird (id p9)"
  grep -qx "https://api.supabird.io/v1/jobs/j1" "$FAKE/args.2"
}

@test "shows the API error and fails" {
  reply 1 402 '{"error":"plan_required","message":"Pro or trial needed"}'
  run "$PWD/hooks/post-command"

  assert_failure
  assert_output --partial "HTTP 402 plan_required: Pro or trial needed"
}

@test "reads the note from a file and keeps its lines" {
  unset BUILDKITE_PLUGIN_SUPABIRD_TEXT
  printf 'Line "one"\nLine two\n' > "$FAKE/note.md"
  export BUILDKITE_PLUGIN_SUPABIRD_TEXT_FILE="$FAKE/note.md"
  run "$PWD/hooks/post-command"

  assert_success
  run jq -r .text "$FAKE/body.1"
  assert_output $'Line "one"\nLine two'
}

@test "sends nothing when the command failed" {
  export BUILDKITE_COMMAND_EXIT_STATUS=1
  run "$PWD/hooks/post-command"

  assert_success
  [ ! -e "$FAKE/count" ]
}
