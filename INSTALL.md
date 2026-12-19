# INSTALL.md — instructions for Claude Code (AI agent)

You are Claude Code and the user asked you to install this status line. Follow the steps
in order. After each step, check the "Good result" line and tell the user briefly what you
found. If a check fails, stop and report; do not improvise.

Rules (read first):

- Never read, print, or edit `~/.claude/.credentials.json`, tokens, `.env` files, or anything
  that looks like a secret. Never print the full `~/.claude/settings.json`; only the
  `statusLine` key is ever shown.
- Never overwrite `settings.json`. Only merge the `statusLine` key, after a backup.
- Do not install anything (jq, packages) without asking the user first.
- Do not use `sudo` unless the user explicitly approves that exact command.
- Run every command in a **bash** shell (on Windows: Git Bash, which Claude Code already uses).

## 1. Detect the platform

```bash
uname -s; echo "SHELL=$SHELL"; bash --version | head -1
```

Good result: `Linux`, `Darwin` (macOS), or something starting with `MINGW`/`MSYS` (Windows,
Git Bash). Tell the user what you found. If this is Windows without Git Bash (PowerShell
only), stop: this script needs bash; tell the user to install Git for Windows.

## 2. Check for jq

```bash
command -v jq && jq --version
```

Good result: a path and a version. If jq is missing, **tell the user and ask before
installing**. Options to offer (pick the one that fits the platform):

- Debian/Ubuntu: `sudo apt install jq` · Fedora: `sudo dnf install jq` · Arch: `sudo pacman -S jq`
- macOS: `brew install jq`
- Windows: `winget install jqlang.jq` or `scoop install jq` (then open a new Git Bash)
- No root / immutable systems (e.g. SteamOS): download the static binary to `~/.local/bin`:
  `mkdir -p ~/.local/bin && curl -fL https://github.com/jqlang/jq/releases/latest/download/jq-linux-amd64 -o ~/.local/bin/jq && chmod +x ~/.local/bin/jq`
  (use `jq-linux-arm64` on ARM; check the releases page if the asset name returns 404;
  make sure `~/.local/bin` is in `PATH`).

Re-run the check afterwards.

## 3. Get the files

Preferred (git exists on all three platforms):

```bash
TMPD=$(mktemp -d) && git clone --depth 1 https://github.com/Sethndd/claude-code-statusline "$TMPD/csl" && SRC="$TMPD/csl" && ls "$SRC/statusline.sh"
```

Fallback if git or the clone fails (needs only curl, or your WebFetch tool saving the raw
file):

```bash
TMPD=$(mktemp -d) && SRC="$TMPD/csl" && mkdir -p "$SRC/tests/fixtures" \
&& curl -fsSL https://raw.githubusercontent.com/Sethndd/claude-code-statusline/main/statusline.sh -o "$SRC/statusline.sh" \
&& curl -fsSL https://raw.githubusercontent.com/Sethndd/claude-code-statusline/main/tests/fixtures/full.json -o "$SRC/tests/fixtures/full.json"
```

If the user pasted the script contents instead, write them to `$SRC/statusline.sh` and use
the inline sample in step 5.

Good result: `$SRC/statusline.sh` exists. Keep `SRC` set for the next steps (run steps 3–5
in the same shell, or re-set it). The clone is only a source: the installed copy in step 4
does not depend on it.

## 4. Install the script and merge the `statusLine` setting

Show the user any existing status line first (this prints only that one key):

```bash
jq -c '.statusLine // "none"' ~/.claude/settings.json 2>/dev/null || echo "no settings.json yet"
```

If a *different* `statusLine` already exists, show it to the user and **ask before
replacing**. Then run the block below as one command. It: backs up `settings.json` to a
dated `.bak-…` file, copies the script to `~/.claude/statusline.sh`, and merges only the
`statusLine` key with jq (every other key is preserved). It refuses to replace a different
existing `statusLine` unless `REPLACE_OK=1` is set (set it only after the user agreed); in
that case it exits with code 2 and changes nothing.

<!-- install-block:start -->
```bash
(
set -eu
SRC=${SRC:?set SRC to the directory containing statusline.sh}
DEST="$HOME/.claude/statusline.sh"
SETTINGS="$HOME/.claude/settings.json"
WANT='{"type":"command","command":"~/.claude/statusline.sh"}'
mkdir -p "$HOME/.claude"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
jq -e 'type == "object"' "$SETTINGS" >/dev/null
existing=$(jq -c '.statusLine // empty' "$SETTINGS")
if [ -n "$existing" ] && [ "$existing" != "$(printf '%s' "$WANT" | jq -c .)" ] && [ "${REPLACE_OK:-}" != 1 ]; then
  echo "EXISTING statusLine: $existing"
  echo "Ask the user, then re-run with REPLACE_OK=1"
  exit 2
fi
BAK="$SETTINGS.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$SETTINGS" "$BAK"
cp "$SRC/statusline.sh" "$DEST"
chmod +x "$DEST"
jq --argjson sl "$WANT" '.statusLine = $sl' "$SETTINGS" > "$SETTINGS.tmp"
jq -e . "$SETTINGS.tmp" >/dev/null
cat "$SETTINGS.tmp" > "$SETTINGS"
rm -f "$SETTINGS.tmp"
echo "backup: $BAK"
echo "installed: $DEST"
)
```
<!-- install-block:end -->

Good result: it prints `backup: …` and `installed: …`, exit code 0. Tell the user both
paths. If jq reports a parse error, `settings.json` is not valid JSON: stop and tell the
user (nothing was changed). The `command` value `~/.claude/statusline.sh` (with forward
slashes, `~` allowed) is the form documented at https://code.claude.com/docs/en/statusline
for macOS, Linux and Windows with Git Bash.

## 5. Verify

Pipe the sample data through the *installed* script (the timestamp is set to two hours from
now so the reset time looks realistic):

```bash
jq --arg d "$PWD" --argjson t "$(( $(date +%s) + 8000 ))" \
  '.workspace.current_dir = $d | .rate_limits.five_hour.resets_at = $t' \
  "$SRC/tests/fixtures/full.json" | ~/.claude/statusline.sh
```

Good result: one colored line with, in order, a repo segment (`demo-repo`), a context
segment `43%`, a gauge at `63%`, a clock segment like `~2h 13m (…)`, and
`Opus 5 ✨ High`. A `🔧 +N -M` segment appears only if the current directory is a git
repo. If the line is empty or shows `jq not found`, go back to step 2. Show the user the
output (the colors may not render in your tool output; that is fine).

## 6. Activation

Claude Code reloads settings automatically and runs the script as soon as the file is
saved, so a restart is normally not needed (per the official docs). Two caveats to mention:
the status line stays blank until the workspace trust dialog is accepted for the folder,
and it only shows rate-limit data for claude.ai Pro/Max/Ultra accounts, after the first
API response. If nothing appears, suggest restarting Claude Code and running
`claude --debug`.

You may delete the temporary clone: `rm -rf "$TMPD"`.

## 7. Undo

Tell the user how to undo. Preferred (removes only the status line, keeps later settings
changes):

```bash
jq 'del(.statusLine)' ~/.claude/settings.json > ~/.claude/settings.json.tmp \
  && cat ~/.claude/settings.json.tmp > ~/.claude/settings.json && rm ~/.claude/settings.json.tmp
rm ~/.claude/statusline.sh
```

Or restore the whole file from the backup printed in step 4:
`cp "<backup path>" ~/.claude/settings.json`. If a different status line existed before,
restoring the backup brings it back.

## Final report to the user

Say: platform detected, whether jq was already present or what was installed (with
permission), the backup path, the installed script path, the verification output, and the
undo command.
