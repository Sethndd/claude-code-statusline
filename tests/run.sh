#!/usr/bin/env bash
# Test runner for statusline.sh. Needs only bash, jq, git, awk and the usual coreutils.
# Usage: tests/run.sh            (run everything)
#        SHOW=1 tests/run.sh     (also print the actual output of every case)
#
# Time-dependent output is made deterministic with STATUSLINE_NOW (a fixed "now")
# and TZ=UTC; fixtures store resets_at relative to that same fixed now.

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/statusline.sh"
FIX="$ROOT/tests/fixtures"
ESC=$(printf '\033')
export STATUSLINE_NOW=1700000000
export TZ=UTC
unset NO_COLOR

WORK=$(mktemp -d 2>/dev/null || mktemp -d -t slt)
trap 'rm -rf "$WORK"' EXIT

pass=0
fail=0

strip_ansi() { sed "s/${ESC}\[[0-9;]*m//g"; }

ok() { pass=$((pass + 1)); echo "ok   - $1"; }
bad() {
  fail=$((fail + 1))
  echo "FAIL - $1"
  printf '       expected: %s\n       actual:   %s\n' "$2" "$3"
}
# check <name> <expected> <actual>
check() {
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "$2" "$3"; fi
}
check_contains() {
  case "$3" in *"$2"*) ok "$1" ;; *) bad "$1" "(contains) $2" "$3" ;; esac
}
check_lacks() {
  case "$3" in *"$2"*) bad "$1" "(must not contain) $2" "$3" ;; *) ok "$1" ;; esac
}

# --- Throwaway git repo: branch "main", HEAD -> working tree is +3 -1 ---------
REPO="$WORK/demo-repo"
mkdir -p "$REPO"
(
  cd "$REPO" || exit 1
  git init -q .
  git symbolic-ref HEAD refs/heads/main
  git config user.email t@example.invalid
  git config user.name tester
  git config commit.gpgsign false
  printf 'a\nb\nc\n' > f.txt
  git add f.txt
  git commit -q -m init
  printf 'a\nb2\nb3\nc\nd\n' > f.txt   # b removed; b2, b3, d added
) >/dev/null 2>&1
# Repo with an unborn branch (no commits yet): the branch name must still show.
EMPTYREPO="$WORK/empty-repo"
mkdir -p "$EMPTYREPO"
(
  cd "$EMPTYREPO" || exit 1
  git init -q .
  git symbolic-ref HEAD refs/heads/main
) >/dev/null 2>&1
# Windows-style form of the same path: every "/" becomes "\" (e.g. \tmp\x\demo-repo).
# The script must turn it back into a usable path.
WINREPO=${REPO//\//\\}

# run_fixture <fixture-name> -> raw output of the script on that fixture
run_fixture() {
  jq -c --arg r "$REPO" --arg w "$WINREPO" --arg e "$EMPTYREPO" '
    (.workspace.current_dir? // empty) |= (if . == "__REPO__" then $r elif . == "__WINPATH__" then $w elif . == "__EMPTYREPO__" then $e else . end)
  ' "$FIX/$1.json" 2>/dev/null | bash "$SCRIPT" 2>"$WORK/stderr"
}
plain() { run_fixture "$1" | strip_ansi; }

# case_plain <name> <fixture> <expected plain output>
case_plain() {
  local actual
  actual=$(plain "$2")
  [ -n "${SHOW:-}" ] && printf '   [%s] %s\n' "$2" "$actual"
  check "$1" "$3" "$actual"
  if [ -s "$WORK/stderr" ]; then bad "$1: stderr must be empty" "" "$(cat "$WORK/stderr")"; fi
}

# --- Rendering cases (plain text, ANSI stripped) ---------------------------
case_plain "full data" full \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "no rate_limits" no_rate_limits \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🧩 Opus 5 ✨ High"
case_plain "7-day only (~3d)" seven_day_only \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🚀 ████████████████░░░░ 80% | ⏰ ~3d (10:15 PM) | 🧩 Opus 5 ✨ High"
case_plain "no git repo (directory missing)" no_git \
  "📁 demo-repo | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "not a directory" not_a_directory \
  "📁 demo-repo | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "repo name derived from cwd" no_repo_name \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "Windows backslash path" windows_path \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "repo without commits" no_commits \
  "📁 empty-repo (main) | 🔧 +0 -0 | 🧩 Opus 5"
case_plain "missing model" missing_model \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM)"
case_plain "no effort" no_effort \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5"
case_plain "usage 0%" usage_0 \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 0% | 💤 ░░░░░░░░░░░░░░░░░░░░ 0% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "usage 50%" usage_50 \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 50% | ⚡️ ██████████░░░░░░░░░░ 50% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "usage 95%" usage_95 \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 95% | 🚨 ███████████████████░ 95% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "usage 100%" usage_100 \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 100% | 🚨 ████████████████████ 100% | ⏰ ~2h 13m (12:26 AM) | 🧩 Opus 5 ✨ High"
case_plain "huge ETA (400d)" eta_huge \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 10% | ⚡️ ██████░░░░░░░░░░░░░░ 30% | ⏰ ~400d (10:13 PM) | 🧩 Opus 5 ✨ High"
case_plain "tiny ETA (20s -> ~1m)" eta_tiny \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 10% | ⚡️ ██████░░░░░░░░░░░░░░ 30% | ⏰ ~1m (10:13 PM) | 🧩 Opus 5 ✨ High"
case_plain "exact hours (~2h)" eta_hours_exact \
  "📁 demo-repo (main) | 🔧 +3 -1 | 📦 10% | ⚡️ ██████░░░░░░░░░░░░░░ 30% | ⏰ ~2h (12:13 AM) | 🧩 Opus 5 ✨ High"
case_plain "partial JSON (model only)" partial "🧩 Sonnet 5"
case_plain "wrong field types" wrong_types ""
case_plain "invalid JSON" invalid_json ""

# --- Empty stdin: no hang, blank line, nothing on stderr --------------------
actual=$(bash "$SCRIPT" </dev/null 2>"$WORK/stderr")
check "empty stdin prints a blank line" "" "$actual"
if [ -s "$WORK/stderr" ]; then bad "empty stdin: stderr must be empty" "" "$(cat "$WORK/stderr")"; fi

bash "$SCRIPT" < "$FIX/invalid_json.json" >/dev/null 2>&1
check "exit code 0 on invalid JSON" "0" "$?"

# --- Colors -------------------------------------------------------------------
colored=$(run_fixture full)
check_contains "default output has ANSI colors" "${ESC}[38;2;204;153;51m" "$colored"
nocolor=$(NO_COLOR=1 run_fixture full)
check_lacks "NO_COLOR removes every escape" "$ESC" "$nocolor"
check "NO_COLOR text equals stripped text" "$(plain full)" "$nocolor"

# --- Gauge is always 20 blocks wide -------------------------------------------
for f in usage_0 usage_50 usage_95 usage_100 full; do
  line=$(plain "$f"); line=${line//█/@}; line=${line//░/@}; line=${line//[!@]/}; blocks=${#line}
  check "gauge width is 20 ($f)" "20" "$blocks"
done

# --- jq missing: one-line hint, exit 0 ----------------------------------------
actual=$(PATH=/nonexistent "$BASH" "$SCRIPT" < "$FIX/full.json" 2>"$WORK/stderr"; echo "rc=$?")
check "jq missing prints hint and exits 0" "statusline: jq not found (see README)
rc=0" "$actual"
if [ -s "$WORK/stderr" ]; then bad "jq missing: stderr must be empty" "" "$(cat "$WORK/stderr")"; fi

# --- BSD date emulation ---------------------------------------------------------
# PATH shim: "date -d" fails like BSD date does, "date -r <epoch> <fmt>" works.
# This is an EMULATION of the macOS code path, not a real macOS run.
REAL_DATE=$(command -v date)
SHIM="$WORK/shim"
mkdir -p "$SHIM"
cat > "$SHIM/date" <<EOF
#!/bin/sh
REAL="$REAL_DATE"
case "\$1" in
  -d) echo "date: illegal option -- d" >&2; exit 1 ;;
  -r) shift; e="\$1"; shift; "\$REAL" -d "@\$e" "\$@" 2>/dev/null || "\$REAL" -r "\$e" "\$@" ;;
  *)  exec "\$REAL" "\$@" ;;
esac
EOF
chmod +x "$SHIM/date"
expected=$(plain full)
actual=$(PATH="$SHIM:$PATH" plain full)
check "BSD-style date fallback (emulated)" "$expected" "$actual"
check_contains "fallback output still has the clock time" "(12:26 AM)" "$actual"

echo
echo "passed: $pass  failed: $fail"
[ "$fail" -eq 0 ]
