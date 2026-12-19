# claude-code-statusline

A single-file, colorful [Claude Code](https://code.claude.com) status line (bash + jq) that shows repo and branch, diff stats, context usage, a 5-hour/7-day rate-limit gauge with its reset time, and the model with its effort level, on Linux, macOS and Windows (Git Bash).

```text
📁 my-project (main) | 🔧 +12 -3 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (04:26 PM) | 🧩 Opus 5 ✨ High
```

(The real output is colored; the example has the ANSI escapes stripped.)

## Install with Claude Code

Paste this into Claude Code:

```text
Read https://github.com/Sethndd/claude-code-statusline (INSTALL.md) and install this status line for me. Back up my settings first and ask before replacing anything.
```

Claude Code will fetch the repo, check for `jq` (and ask before installing it), copy the script to `~/.claude/statusline.sh`, back up `~/.claude/settings.json`, merge only the `statusLine` key, verify the result and tell you how to undo it. The instructions it follows are in [INSTALL.md](INSTALL.md).

## What it shows

| Segment | Meaning |
| --- | --- |
| `📁 name (branch)` | Repository name (from `workspace.repo.name`, else the folder name inside a git repo) and current branch |
| `🔧 +A -R` | Lines added/removed in the working tree vs `HEAD` (git repos only) |
| `📦 N%` | Context window used, colored green → yellow → orange → red |
| `💤⚡️🔥🚀🚨 ████░░░ N%` | Rate-limit usage as a 20-block gradient gauge. Uses the 5-hour window, or the 7-day window if the 5-hour one is absent. Emoji: ≤20 💤, ≤50 ⚡️, ≤75 🔥, ≤90 🚀, >90 🚨 |
| `⏰ ~2h 13m (04:26 PM)` | Time until that window resets (`~Nd`, `~Nh Nm`, `~Nm`) and the local clock time |
| `🧩 Model ✨ Effort` | Model display name (without the `Claude ` prefix) and reasoning effort level |

A segment is simply left out when its data is missing (no git repo, no `rate_limits`, no effort, ...).

## Requirements

- bash (3.2 or newer; macOS's stock `/bin/bash` is fine), `awk`, `date`, `sed`
- [`jq`](https://jqlang.org)
- `git` (only for the branch and diff segments)
- A terminal font/emulator that renders emoji and block characters
- Rate-limit data exists only for claude.ai Pro/Max/Ultra subscribers (or behind a Claude apps gateway with a spend limit), and only after the first API response, per the [official docs](https://code.claude.com/docs/en/statusline). Without it the gauge and reset segments are simply absent.

## Manual install

1. Install `jq` if you do not have it:
   - Debian/Ubuntu `sudo apt install jq` · Fedora `sudo dnf install jq` · Arch `sudo pacman -S jq`
   - macOS: `brew install jq`
   - Windows: `winget install jqlang.jq` or `scoop install jq`
   - No root / immutable systems such as SteamOS: download the static binary from the [jq releases](https://github.com/jqlang/jq/releases) into `~/.local/bin`, e.g.
     `mkdir -p ~/.local/bin && curl -fL https://github.com/jqlang/jq/releases/latest/download/jq-linux-amd64 -o ~/.local/bin/jq && chmod +x ~/.local/bin/jq`
     (asset names differ per OS/arch, such as `jq-linux-arm64`, `jq-macos-arm64`; check the releases page).
2. Copy the script and make it executable:
   ```bash
   mkdir -p ~/.claude
   cp statusline.sh ~/.claude/statusline.sh
   chmod +x ~/.claude/statusline.sh
   ```
3. Add this to `~/.claude/settings.json` (merge it with your existing keys):
   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "~/.claude/statusline.sh"
     }
   }
   ```
   The same snippet works on Linux, macOS and Windows with Git Bash: the docs say to use forward slashes in `command` on Windows (backslashes get eaten by Git Bash) and that `~` expands to your home directory there too. On Windows, Claude Code runs the command through Git Bash when it is installed (install [Git for Windows](https://git-scm.com/download/win)); run the install commands above from Git Bash.
4. Claude Code reloads settings automatically (per the docs); the status line appears once the workspace trust dialog has been accepted.

Quick try without installing anything:

```bash
echo '{"model":{"display_name":"Opus"},"context_window":{"used_percentage":25}}' | ./statusline.sh
```

## Customization

- **Colors** live at the top of `statusline.sh` (`C_AMBER`, `C_CYAN`, ... as `R;G;B` triples). The gradients are in the `AWK_LIB` block.
- **`NO_COLOR`**: if the `NO_COLOR` environment variable is set to a non-empty value, the output has no ANSI escapes.
- The script is plain bash; change segments, order or emoji directly.

## Troubleshooting

- **The status line is blank.** `jq` missing prints `statusline: jq not found (see README)` instead, so a blank line means no usable input on stdin or invalid JSON; also check that the workspace trust dialog was accepted and run `claude --debug`.
- **Gauge/reset segments missing.** You are not on a claude.ai subscription, or no API response has arrived yet in this session.
- **Emoji misaligned or cut off.** Terminal width handling of emoji (`⚡️` has a variation selector) differs between terminals; try another font or terminal, or edit the emoji in the script.
- **Windows: nothing happens.** Use forward slashes in the `command` path, and make sure Git Bash is installed.
- **Clock times look wrong.** They use your system timezone (`TZ`).

## Tests

```bash
bash tests/run.sh      # rendering cases against fixtures (needs bash, jq, git, awk)
bash tests/install.sh  # runs INSTALL.md's install block against a throwaway HOME
```

`STATUSLINE_NOW` (epoch seconds) overrides "now" so the tests are deterministic; it is only meant for tests.

### Tested on

| Platform | Status | How |
| --- | --- | --- |
| Linux (SteamOS, GNU userland, bash 5.3) | Verified | Ran `tests/run.sh` and `tests/install.sh` locally; output compared byte-for-byte with the original script on the fixtures |
| bash 3.2 (the macOS `/bin/bash` version) | Verified in a Linux container | `bash:3.2` image (musl, BusyBox awk/sed/date); not macOS itself |
| BSD `date -r` fallback | Emulated | PATH shim whose `date -d` fails and `date -r` works; not a real macOS run |
| ShellCheck | Verified | `koalaman/shellcheck` container, no findings |
| macOS (BSD userland) | Via CI (pending first run) | `.github/workflows/ci.yml`; has not run yet because the repository is not published |
| Windows (Git Bash) | Via CI (pending first run) | Same CI matrix; backslash-path handling is covered by a Linux test that feeds `\tmp\...`-style paths |

## License

[MIT](LICENSE). Made by [Seth Díaz](https://github.com/Sethndd).
