#!/bin/bash
# Claude Code statusline: dir(branch) · model · context left · 5h/7d rate limits · cost
# Input: JSON on stdin (see https://code.claude.com/docs/en/statusline)

input=$(cat)

IFS=$'\x1f' read -r MODEL CTX_LEFT COST FH FH_RESET SD SD_RESET DIR <<< "$(jq -r '[
  (.model.display_name // "?"),
  (.context_window.remaining_percentage // 100 | floor),
  (.cost.total_cost_usd // 0),
  (.rate_limits.five_hour.used_percentage // -1 | floor),
  (.rate_limits.five_hour.resets_at // ""),
  (.rate_limits.seven_day.used_percentage // -1 | floor),
  (.rate_limits.seven_day.resets_at // ""),
  (.workspace.current_dir // ".")
] | map(tostring) | join("\u001f")' <<< "$input")"

RST=$'\033[0m'; DIM=$'\033[2m'; GRN=$'\033[32m'; YLW=$'\033[33m'; RED=$'\033[31m'; CYN=$'\033[36m'

# color by "how much is left" (higher = better)
left_color() { if [ "$1" -ge 50 ]; then echo "$GRN"; elif [ "$1" -ge 20 ]; then echo "$YLW"; else echo "$RED"; fi; }
# color by "how much is used" (lower = better)
used_color() { if [ "$1" -lt 60 ]; then echo "$GRN"; elif [ "$1" -lt 85 ]; then echo "$YLW"; else echo "$RED"; fi; }

# HH:MM from resets_at (unix ts or ISO string)
fmt_reset() {
  case "$1" in
    ''|null) ;;
    *[!0-9]*) echo "$1" | sed -nE 's/.*T([0-9]{2}:[0-9]{2}).*/\1/p' ;;
    *) date -r "$1" +%H:%M 2>/dev/null ;;
  esac
}

# dir(branch)
BR=$(git -C "$DIR" branch --show-current 2>/dev/null)
LOC="${CYN}$(basename "$DIR")${RST}"
[ -n "$BR" ] && LOC="$LOC${DIM}($BR)${RST}"

# context: 5-cell usage bar + % left
USED=$((100 - CTX_LEFT))
FILLED=$(((USED + 10) / 20)); [ "$FILLED" -gt 5 ] && FILLED=5
BAR=""
for ((i = 0; i < 5; i++)); do if [ "$i" -lt "$FILLED" ]; then BAR+="▮"; else BAR+="▯"; fi; done
CTX="$(left_color "$CTX_LEFT")${BAR} ${CTX_LEFT}%${RST}${DIM} ctx left${RST}"

OUT="$LOC ${DIM}│${RST} $MODEL ${DIM}│${RST} $CTX"

if [ "$FH" -ge 0 ]; then
  T=$(fmt_reset "$FH_RESET")
  OUT+=" ${DIM}│${RST} $(used_color "$FH")5h ${FH}%${RST}"
  [ -n "$T" ] && OUT+="${DIM} ↻$T${RST}"
fi
if [ "$SD" -ge 0 ]; then
  OUT+=" ${DIM}│${RST} $(used_color "$SD")7d ${SD}%${RST}"
fi

COST_FMT=$(printf '%.2f' "$COST" 2>/dev/null || echo "$COST")
OUT+=" ${DIM}│ \$${COST_FMT}${RST}"

printf '%s\n' "$OUT"
