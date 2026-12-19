#!/usr/bin/env bash
# Claude Code status line: repo/branch, diff stats, context %, rate-limit gauge,
# reset ETA, model/effort.  One script for Linux, macOS (bash 3.2) and Windows (Git Bash).
#
# Reads the status line JSON on stdin, prints exactly one line on stdout.
# It must never break Claude Code: no errors on stderr, always exit 0.
# Requires: bash, jq, awk, git (git only for the repo/diff segments).

# --- Guards ---------------------------------------------------------------
if ! command -v jq >/dev/null 2>&1; then
  echo "statusline: jq not found (see README)"
  exit 0
fi
# Run by hand in a terminal with nothing piped in: do not wait for input.
if [ -t 0 ]; then
  exit 0
fi

# awk must parse "12.5" with a dot whatever the user's locale is.
export LC_NUMERIC=C

input=$(cat)

# --- Parse JSON (one jq call; fields joined by the ASCII unit separator) ---
# g() yields "" for missing, null or wrongly-typed fields instead of failing.
# Newlines/CRs inside values are flattened so they cannot split fields.
fields=$(printf '%s' "$input" | jq -r '
  def g(f): try (f // "") catch "";
  [ g(.workspace.current_dir // .cwd),
    g(.workspace.repo.name),
    g(.model.display_name),
    g(.effort.level),
    g(.context_window.used_percentage),
    g(.rate_limits.five_hour.used_percentage),
    g(.rate_limits.five_hour.resets_at),
    g(.rate_limits.seven_day.used_percentage),
    g(.rate_limits.seven_day.resets_at)
  ] | map(tostring | gsub("[\r\n]"; " ")) | join("\u001f")' 2>/dev/null)
# A native Windows jq.exe may terminate lines with CRLF.
fields=${fields//$'\r'/}

cwd="" repo_name="" model_name="" effort="" ctx_pct=""
five_pct="" five_reset="" week_pct="" week_reset=""
IFS=$'\x1f' read -r cwd repo_name model_name effort ctx_pct \
  five_pct five_reset week_pct week_reset <<EOF
$fields
EOF

# Keep only plain numbers; anything else is treated as "absent".
num_re='^-?[0-9]+(\.[0-9]+)?$'
int_re='^[0-9]+$'
[[ $ctx_pct =~ $num_re ]] || ctx_pct=""
[[ $five_pct =~ $num_re ]] || five_pct=""
[[ $week_pct =~ $num_re ]] || week_pct=""
five_reset=${five_reset%%.*}
week_reset=${week_reset%%.*}
[[ $five_reset =~ $int_re ]] || five_reset=""
[[ $week_reset =~ $int_re ]] || week_reset=""

model_name=${model_name#Claude }

# Windows paths: C:\Users\x\proj -> C:/Users/x/proj (Git Bash accepts that form).
cwd=${cwd//\\//}

# --- Colors (truecolor, muted palette) — edit here ------------------------
# Each value is "R;G;B". NO_COLOR (any non-empty value) disables all escapes.
C_SEP="90;90;90"
C_AMBER="204;153;51"
C_CYAN="110;180;180"
C_ADD="100;190;100"
C_DEL="200;95;95"
C_BLUEGRAY="115;135;155"
C_LAVENDER="180;165;215"
C_LAVENDER_DIM="140;130;170"

if [ -n "${NO_COLOR:-}" ]; then
  use_color=0
  RESET="" BOLD=""
else
  use_color=1
  RESET=$'\033[0m'
  BOLD=$'\033[1m'
fi

# fg "R;G;B" -> foreground escape (empty when colors are off)
fg() {
  if [ "$use_color" = 1 ]; then
    printf '\033[38;2;%sm' "$1"
  fi
}

SEP=" $(fg "$C_SEP")|${RESET} "

# awk helpers: 4-stop gradient (green->yellow->orange->red) for context,
# 3-stop gradient (green->yellow->red) for the usage gauge.
AWK_LIB='
function color4(p,   seg,t,r,g,b) {
  if (p<0) p=0; if (p>100) p=100
  seg=p/100*3
  if (seg<1)      {t=seg;   r=0+(220-0)*t;    g=200+(200-200)*t; b=80+(0-80)*t}
  else if (seg<2) {t=seg-1; r=220+(230-220)*t; g=200+(130-200)*t; b=0+(20-0)*t}
  else            {t=seg-2; if(t>1)t=1; r=230+(220-230)*t; g=130+(40-130)*t; b=20+(20-20)*t}
  return sprintf("%d;%d;%d", r, g, b)
}
function color3(p,   seg,t,r,g,b) {
  if (p<0) p=0; if (p>100) p=100
  seg=p/100*2
  if (seg<1)      {t=seg;   r=0+(220-0)*t;    g=200+(200-200)*t; b=80+(0-80)*t}
  else            {t=seg-1; if(t>1)t=1; r=220+(220-220)*t; g=200+(40-200)*t; b=0+(20-0)*t}
  return sprintf("%d;%d;%d", r, g, b)
}
'

line=""
add_part() {
  if [ -z "$line" ]; then line="$1"; else line="$line$SEP$1"; fi
}

# --- Repository (branch) --------------------------------------------------
branch=""
if [ -n "$cwd" ] && [ -d "$cwd" ]; then
  # On a branch with no commits yet, rev-parse prints "HEAD" and fails; symbolic-ref still knows the name.
  branch=$(git -C "$cwd" --no-optional-locks rev-parse --abbrev-ref HEAD 2>/dev/null) ||
    branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)
fi
if [ -z "$repo_name" ] && [ -n "$branch" ]; then
  trimmed=${cwd%/}
  repo_name=${trimmed##*/}
fi
if [ -n "$repo_name" ]; then
  seg="📁 ${BOLD}$(fg "$C_AMBER")${repo_name}${RESET}"
  if [ -n "$branch" ]; then
    seg="$seg $(fg "$C_CYAN")(${branch})${RESET}"
  fi
  add_part "$seg"
fi

# --- Code activity --------------------------------------------------------
if [ -n "$branch" ]; then
  # LC_ALL=C keeps git's "insertion"/"deletion" wording independent of the user's language.
  stat=$(LC_ALL=C git -C "$cwd" --no-optional-locks diff --shortstat HEAD 2>/dev/null)
  added=0 removed=0
  ins_re='([0-9]+) insertion'
  del_re='([0-9]+) deletion'
  [[ $stat =~ $ins_re ]] && added=${BASH_REMATCH[1]}
  [[ $stat =~ $del_re ]] && removed=${BASH_REMATCH[1]}
  add_part "🔧 $(fg "$C_ADD")+${added}${RESET} $(fg "$C_DEL")-${removed}${RESET}"
fi

# --- Context --------------------------------------------------------------
if [ -n "$ctx_pct" ]; then
  ctx_out=$(awk -v p="$ctx_pct" "$AWK_LIB"'BEGIN{printf "%.0f %s", p, color4(p)}')
  read -r ctx_rounded ctx_rgb <<EOF
$ctx_out
EOF
  add_part "📦 $(fg "$ctx_rgb")${ctx_rounded}%${RESET}"
fi

# --- Usage gauge + reset (prefer the 5h window, fall back to 7d) ----------
usage_pct="" reset_at=""
if [ -n "$five_pct" ]; then
  usage_pct=$five_pct
  reset_at=$five_reset
elif [ -n "$week_pct" ]; then
  usage_pct=$week_pct
  reset_at=$week_reset
fi

if [ -n "$usage_pct" ]; then
  # Output: <emoji level 0-4> <usage R;G;B> <20-block bar>  (no spaces inside fields)
  gauge=$(awk -v p="$usage_pct" -v color="$use_color" "$AWK_LIB"'BEGIN{
  esc = sprintf("%c", 27)
  if (p>90) lv=4; else if (p>75) lv=3; else if (p>50) lv=2; else if (p>20) lv=1; else lv=0
  filled = int(p/100*20+0.5); if (filled<0) filled=0; if (filled>20) filled=20
  bar = ""
  for (i=1; i<=20; i++) {
    if (i<=filled) {
      pos = sprintf("%.4f", (i-1)/19*100) + 0
      if (color) bar = bar esc "[38;2;" color3(pos) "m█" esc "[0m"; else bar = bar "█"
    } else {
      if (color) bar = bar esc "[38;2;60;60;60m░" esc "[0m"; else bar = bar "░"
    }
  }
  printf "%d %s %s", lv, color3(p), bar
}')
  read -r level usage_rgb bar <<EOF
$gauge
EOF
  case "$level" in
    4) emoji="🚨" ;;
    3) emoji="🚀" ;;
    2) emoji="🔥" ;;
    1) emoji="⚡️" ;;
    *) emoji="💤" ;;
  esac
  usage_rounded=$(awk -v p="$usage_pct" 'BEGIN{printf "%.0f", p}')
  add_part "$emoji $bar $(fg "$usage_rgb")${usage_rounded}%${RESET}"
fi

if [ -n "$reset_at" ]; then
  # GNU date takes -d "@epoch"; BSD/macOS date takes -r epoch. Try one, then the other.
  reset_time=$(date -d "@$reset_at" "+%I:%M %p" 2>/dev/null) ||
    reset_time=$(date -r "$reset_at" "+%I:%M %p" 2>/dev/null) ||
    reset_time=""
  # STATUSLINE_NOW (epoch seconds) exists only so the tests are deterministic.
  now_epoch=${STATUSLINE_NOW:-$(date +%s)}

  eta=$(awk -v r="$reset_at" -v n="$now_epoch" 'BEGIN{
    diff = r - n
    if (diff < 0) diff = 0
    if (diff >= 86400) {
      printf "~%dd", int(diff / 86400)
    } else if (diff >= 3600) {
      h = int(diff / 3600); m = int((diff % 3600) / 60)
      if (m == 0) printf "~%dh", h; else printf "~%dh %dm", h, m
    } else {
      m = int(diff / 60); if (m < 1) m = 1
      printf "~%dm", m
    }
  }')

  if [ -n "$reset_time" ]; then
    add_part "⏰ $(fg "$C_BLUEGRAY")${eta} (${reset_time})${RESET}"
  fi
fi

# --- Model + effort -------------------------------------------------------
if [ -n "$model_name" ]; then
  seg="🧩 ${BOLD}$(fg "$C_LAVENDER")${model_name}${RESET}"
  if [ -n "$effort" ]; then
    effort_cap=$(awk -v s="$effort" 'BEGIN{print toupper(substr(s,1,1)) substr(s,2)}')
    seg="$seg ✨ $(fg "$C_LAVENDER_DIM")${effort_cap}${RESET}"
  fi
  add_part "$seg"
fi

printf '%s\n' "$line"
exit 0
