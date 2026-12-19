#!/usr/bin/env bash
# Tests the install block of INSTALL.md (the very same commands, extracted from the file)
# against a throwaway HOME. Needs only bash and jq.

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
WORK=$(mktemp -d 2>/dev/null || mktemp -d -t slt)
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0
ok() { pass=$((pass + 1)); echo "ok   - $1"; }
bad() { fail=$((fail + 1)); echo "FAIL - $1"; }
assert() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected: $2 / actual: $3)"; fi; }

# Extract the fenced block between the markers (drop the ``` lines).
BLOCK=$(sed -n '/<!-- install-block:start -->/,/<!-- install-block:end -->/p' "$ROOT/INSTALL.md" \
  | grep -v -e '^<!--' -e '^```')
[ -n "$BLOCK" ] || { echo "FAIL - could not extract install block"; exit 1; }

# Shared fixture: a settings.json with unrelated keys and a fake secret-looking value.
seed() {
  mkdir -p "$1/.claude"
  cat > "$1/.claude/settings.json" <<'EOF'
{"model":"opus","env":{"FOO":"bar"},"permissions":{"allow":["Bash(ls:*)"]},"nested":{"a":[1,2,{"b":null}]}}
EOF
}

# 1) Fresh merge into a populated settings.json
H1="$WORK/h1"; seed "$H1"
orig=$(jq -S 'del(.statusLine)' "$H1/.claude/settings.json")
out=$(HOME="$H1" SRC="$ROOT" bash -c "$BLOCK" 2>&1); rc=$?
assert "install exits 0" 0 "$rc"
assert "unrelated keys preserved" "$orig" "$(jq -S 'del(.statusLine)' "$H1/.claude/settings.json")"
assert "statusLine merged" '{"type":"command","command":"~/.claude/statusline.sh"}' "$(jq -c .statusLine "$H1/.claude/settings.json")"
baks=("$H1"/.claude/settings.json.bak-*); nbak=${#baks[@]}
assert "one backup created" 1 "$nbak"
bak=${baks[0]}
assert "backup equals original" "$orig" "$(jq -S . "$bak")"
if [ -f "$H1/.claude/statusline.sh" ]; then ok "script installed"; else bad "script installed"; fi
if [ -x "$H1/.claude/statusline.sh" ]; then ok "script executable"; else bad "script executable"; fi
if [ ! -e "$H1/.claude/settings.json.tmp" ]; then ok "no temp file left"; else bad "no temp file left"; fi
case "$out" in *"backup: "*) ok "prints backup path" ;; *) bad "prints backup path" ;; esac

# 2) Installed script works without the source directory
echo '{"model":{"display_name":"Claude Opus 5"}}' | HOME="$H1" bash "$H1/.claude/statusline.sh" > "$WORK/o.txt" 2>&1
case "$(cat "$WORK/o.txt")" in *"Opus 5"*) ok "installed script runs standalone" ;; *) bad "installed script runs standalone" ;; esac

# 3) Existing different statusLine: refuses (exit 2), file untouched
H2="$WORK/h2"; seed "$H2"
jq '.statusLine = {"type":"command","command":"echo hi"}' "$H2/.claude/settings.json" > "$WORK/x" && cp "$WORK/x" "$H2/.claude/settings.json"
before=$(cat "$H2/.claude/settings.json")
HOME="$H2" SRC="$ROOT" bash -c "$BLOCK" >/dev/null 2>&1; rc=$?
assert "refuses to replace existing statusLine (exit 2)" 2 "$rc"
assert "settings untouched on refusal" "$before" "$(cat "$H2/.claude/settings.json")"
if [ ! -e "$H2/.claude/statusline.sh" ]; then ok "no script copied on refusal"; else bad "no script copied on refusal"; fi

# 4) Same, with consent
HOME="$H2" SRC="$ROOT" REPLACE_OK=1 bash -c "$BLOCK" >/dev/null 2>&1; rc=$?
assert "replaces with REPLACE_OK=1" 0 "$rc"
assert "statusLine replaced" '{"type":"command","command":"~/.claude/statusline.sh"}' "$(jq -c .statusLine "$H2/.claude/settings.json")"
assert "other keys still preserved" "$orig" "$(jq -S 'del(.statusLine)' "$H2/.claude/settings.json")"

# 5) Idempotent: running again with our own statusLine already set needs no consent
HOME="$H2" SRC="$ROOT" bash -c "$BLOCK" >/dev/null 2>&1; rc=$?
assert "re-run is idempotent" 0 "$rc"

# 6) No settings.json at all
H3="$WORK/h3"; mkdir -p "$H3"
HOME="$H3" SRC="$ROOT" bash -c "$BLOCK" >/dev/null 2>&1; rc=$?
assert "works without settings.json" 0 "$rc"
assert "settings created with statusLine" '{"statusLine":{"type":"command","command":"~/.claude/statusline.sh"}}' "$(jq -c . "$H3/.claude/settings.json")"

# 7) Invalid settings.json: abort, nothing modified
H4="$WORK/h4"; mkdir -p "$H4/.claude"; printf '{ not json' > "$H4/.claude/settings.json"
HOME="$H4" SRC="$ROOT" bash -c "$BLOCK" >/dev/null 2>&1; rc=$?
if [ "$rc" -ne 0 ]; then ok "invalid settings.json aborts"; else bad "invalid settings.json aborts"; fi
assert "invalid settings.json untouched" '{ not json' "$(cat "$H4/.claude/settings.json")"
if [ ! -e "$H4/.claude/statusline.sh" ]; then ok "no script copied on invalid settings"; else bad "no script copied on invalid settings"; fi

# 8) Undo snippet from INSTALL.md keeps other keys
HOME="$H1" bash -c "jq 'del(.statusLine)' ~/.claude/settings.json > ~/.claude/settings.json.tmp && cat ~/.claude/settings.json.tmp > ~/.claude/settings.json && rm ~/.claude/settings.json.tmp"
assert "undo removes only statusLine" "$orig" "$(jq -S . "$H1/.claude/settings.json")"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
