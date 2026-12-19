# claude-code-statusline

A single-file, colorful [Claude Code](https://code.claude.com) status line (bash + jq) that shows repo and branch, diff stats, context usage, a 5-hour/7-day rate-limit gauge with its reset time, and the model with its effort level, on Linux, macOS and Windows (Git Bash).

## Screenshots

Claude Code v2.1.353, same status line on all three, each terminal with its default font. Only the bottom of the screen is shown. The line below it (`plan mode on` / `auto mode on`) is drawn by Claude Code, not by this script.

| Platform | Terminal | Notes |
| --- | --- | --- |
| Windows 11 | Windows Terminal | The script runs through Git Bash |
| macOS | iTerm2 | |
| Linux (SteamOS) | [Deck Terminal](https://github.com/Sethndd/deck-terminal) (xterm.js) | Steam Deck, Game Mode |

![Status line on Windows Terminal](docs/screenshots/windows.png)

![Status line on iTerm2, macOS](docs/screenshots/macos.png)

![Status line in Deck Terminal, Linux](docs/screenshots/linux.png)

The Windows capture was taken inside a git repository. The macOS and Linux ones were taken outside one, so their `📁` and `🔧` segments are hidden. The gauge emoji also looks different per terminal (`💤` is a color emoji on Windows, `⚡` is a plain glyph on macOS and Linux): the terminal and its font decide that, see [Troubleshooting](#troubleshooting).

The output is colored; see [What it shows](#what-it-shows) for what each segment means and how its look changes.

## Install with Claude Code

Paste this into Claude Code:

```text
Read https://github.com/Sethndd/claude-code-statusline (INSTALL.md) and install this status line for me. Back up my settings first and ask before replacing anything.
```

Claude Code will fetch the repo, check for `jq` (and ask before installing it), copy the script to `~/.claude/statusline.sh`, back up `~/.claude/settings.json`, merge only the `statusLine` key, verify the result and tell you how to undo it. The instructions it follows are in [INSTALL.md](INSTALL.md).

If you already have a different `statusLine`, the installer does not replace it on its own: it shows you the existing one, exits with code 2 and changes nothing until you agree and it re-runs with `REPLACE_OK=1`. That is expected, not a failed install. Your `settings.json` is backed up to a dated `.bak-…` file first, so you can restore your old status line from it.

## Make it yours

Nothing here is set in stone. This status line is a starting point: install it, then bend it to how you work. It is one plain bash file, so once it is installed (`~/.claude/statusline.sh`) your copy is yours to edit, with no build step and nothing to keep in sync.

The quickest way is to ask Claude Code to do it, for example:

```text
Install this status line, but drop the diff segment and use blue tones instead of the amber and cyan.
```

Or edit the script yourself. Where things live:

| To change | Look for this block in `statusline.sh` |
| --- | --- |
| Colors | `# --- Colors`: `C_AMBER`, `C_CYAN`, ... as `R;G;B` triples. The green → yellow → red gradients are in `AWK_LIB` |
| Order of segments | The blocks after `# --- Repository`, one per segment, each ending in `add_part`. Move a block to move the segment |
| Remove a segment | Comment out its `add_part` line. Do not delete the whole `# --- Repository` block: the diff segment relies on the branch lookup done there |
| Gauge emoji and levels | The `case "$level"` block (emoji) and the `lv=` line inside the gauge's `awk` (the 20 / 50 / 75 / 90 thresholds) |
| Gauge width | The `20` in the gauge's `awk` (`filled = ...` and the `for` loop) |
| Separator | `SEP`, near the top of the output section |

- **`NO_COLOR`**: if the `NO_COLOR` environment variable is set to a non-empty value, the output has no ANSI escapes. It looks like this (the empty-block character `░` can render taller than `█` in some fonts, GitHub's included):

  ```text
  📁 my-project (main) | 🔧 +12 -3 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (04:26 PM) | 🧩 Opus 5 ✨ High
  ```

## What it shows

```text
📁 my-project (main) | 🔧 +12 -3 | 📦 43% | 🔥 █████████████░░░░░░░ 63% | ⏰ ~2h 13m (04:26 PM) | 🧩 Opus 5 ✨ High
```

A segment is simply left out when its data is missing (no git repo, no `rate_limits`, no effort, ...).

### `📁 name (branch)`: repository

- **Name:** `workspace.repo.name` from Claude Code, else the folder name when the directory is inside a git repo. No repo and no name: the segment is hidden.
- **Branch:** the current branch. A repo with no commits yet still shows its branch. A detached HEAD shows `(HEAD)`.

### `🔧 +A -R`: code activity

Lines added (green) and removed (red) in the working tree compared with `HEAD` (`git diff --shortstat HEAD`): staged and unstaged changes to tracked files. `+0 -0` means the tree is clean.
**Untracked files are not counted** until you `git add` them. Shown only inside a git repo.

### `📦 N%`: context window

How much of the context window is used, as a number and a color. The color is a continuous gradient, not steps:

| Usage | Color |
| --- | --- |
| 0% | green |
| ~33% | yellow |
| ~67% | orange |
| 100% | red |

### `💤⚡️🔥🚀🚨 ████░░░ N%`: rate-limit gauge

Usage of your subscription limit: the 5-hour window, or the 7-day window if the 5-hour one is absent. It has three parts, and each one changes differently:

- **Emoji** (steps, by usage): up to 20% 💤 · over 20% ⚡️ · over 50% 🔥 · over 75% 🚀 · over 90% 🚨.
- **Bar:** 20 blocks, 5% each (`filled = round(usage / 5)`), so 63% fills 13. The color of a filled block depends on its position, not on the usage: green on the left, yellow in the middle, red on the right. A fuller bar therefore reaches into the red. Empty blocks are dark gray.
- **Number:** colored by the actual value, with the same green → yellow → red gradient as the bar.

### `⏰ ~2h 13m (04:26 PM)`: time to reset

Time until the window used by the gauge resets, then the local clock time (`%I:%M %p`, your system timezone). The format depends on how far away it is:

| Time left | Shown as |
| --- | --- |
| 1 day or more | `~Nd` (whole days, rounded down); expect this with the 7-day window |
| 1 hour or more | `~Nh Nm`, or `~Nh` when the minutes are 0 |
| Under 1 hour | `~Nm` (never less than `~1m`, also once the reset time has passed) |

Hidden when the gauge is.

### `🧩 Model ✨ Effort`: model

The model display name without the `Claude ` prefix, and the reasoning effort level capitalized after the ✨. The effort is left out when Claude Code does not send it.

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

## Troubleshooting

- **The status line is blank.** `jq` missing prints `statusline: jq not found (see README)` instead, so a blank line means no usable input on stdin or invalid JSON; also check that the workspace trust dialog was accepted and run `claude --debug`.
- **The installer stopped with exit code 2 and "EXISTING statusLine".** You already have another status line configured and the installer will not overwrite it without your approval. Nothing was changed. If you want to replace it, confirm and re-run with `REPLACE_OK=1` (Claude Code does this for you once you say yes); the backup it makes first lets you go back.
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
| Linux (Ubuntu) | Verified in CI | GitHub Actions `ubuntu-latest`: render tests, install tests and ShellCheck |
| macOS (BSD userland) | Verified in CI | GitHub Actions `macos-latest`: render and install tests |
| Windows (Git Bash) | Verified in CI | GitHub Actions `windows-latest`: render and install tests; backslash-path handling is also covered by a Linux test that feeds `\tmp\...`-style paths |

## License

[MIT](LICENSE). Made by [Seth Díaz](https://github.com/Sethndd).
