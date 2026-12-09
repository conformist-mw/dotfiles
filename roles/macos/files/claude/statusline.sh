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

# dir(branch) ●changed ↑ahead ↓behind, one git call (counts as in the agterm
# claude-git-info recipe, whose own hooks would fight this line for `session info`)
BR=""; G_AHEAD=0; G_BEHIND=0; G_CHG=0
GS=$(git -C "$DIR" --no-optional-locks status --porcelain=v2 --branch 2>/dev/null)
if [ -n "$GS" ]; then
  read -r BR G_OID G_AHEAD G_BEHIND G_CHG <<< "$(awk '
    /^# branch\.oid /  { oid = substr($3, 1, 7) }
    /^# branch\.head / { head = $3 }
    /^# branch\.ab /   { a = substr($3, 2); b = substr($4, 2) }
    /^[12u?] /         { n++ }
    END { printf "%s %s %d %d %d\n", head, oid, a, b, n }' <<< "$GS")"
  [ "$BR" = "(detached)" ] && BR="@$G_OID"
fi
LOC="${CYN}$(basename "$DIR")${RST}"
[ -n "$BR" ] && LOC="$LOC${DIM}($BR)${RST}"
[ "$G_CHG" -gt 0 ] && LOC+=" ${YLW}●$G_CHG${RST}"
[ "$G_AHEAD" -gt 0 ] && LOC+=" ${CYN}↑$G_AHEAD${RST}"
[ "$G_BEHIND" -gt 0 ] && LOC+=" ${CYN}↓$G_BEHIND${RST}"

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

# Pane map for the agterm claude-recap and claude-pick-conversation recipes: which
# transcript is live in this pane. Their own pane-map-statusline.sh would replace
# this statusline, since Claude Code runs only one.
if [ -n "${AGTERM_SESSION_ID:-}" ]; then
  TRANSCRIPT=$(jq -r '.transcript_path // empty' <<< "$input" 2>/dev/null)
  if [ -n "$TRANSCRIPT" ]; then
    mkdir -p /tmp/claude/panes 2>/dev/null
    printf '%s\n' "$TRANSCRIPT" > "/tmp/claude/panes/${AGTERM_SESSION_ID}.${AGTERM_PANE:-left}" 2>/dev/null
  fi
fi

# Mirror a short summary into the agterm sidebar row (`session info`). Rate limits
# are account-wide, so they stay out of it: every row would show the same numbers.
# No --hide-after: the statusline only re-renders on activity, so an idle session
# would lose its line; the SessionEnd hook clears it instead.
if [ -n "${AGTERM_SESSION_ID:-}" ]; then
  md_escape() { sed -E 's/([][\\`*_~^()])/\\\1/g' <<< "$1"; }
  case "$(left_color "$CTX_LEFT")" in "$GRN") C=green ;; "$YLW") C=yellow ;; *) C=red ;; esac
  INFO="**$(md_escape "$MODEL")** · ^[${CTX_LEFT}%](color: \"$C\") ctx · \$${COST_FMT}"
  if [ -n "$BR" ]; then
    INFO+=" · ^[$(md_escape "$BR")](dim: true)"
    [ "$G_CHG" -gt 0 ] && INFO+=" ^[●$G_CHG](color: \"orange\")"
    [ "$G_AHEAD" -gt 0 ] && INFO+=" ^[↑$G_AHEAD](color: \"blue\")"
    [ "$G_BEHIND" -gt 0 ] && INFO+=" ^[↓$G_BEHIND](color: \"purple\")"
  fi
  # Skip the socket round-trip when nothing changed; the statusline renders often.
  # The cache is also the part the subagent-status recipe (patched set_line) puts
  # first on the line; while its refresher runs it owns the push.
  CACHE="${TMPDIR:-/tmp}/agterm-info-$AGTERM_SESSION_ID"
  RP=$(cat "$HOME/.local/state/agterm-subagents/$AGTERM_SESSION_ID/refresher.pid" 2>/dev/null)
  if [ -n "$RP" ] && kill -0 "$RP" 2>/dev/null; then
    printf '%s' "$INFO" > "$CACHE"
  elif [ "$(cat "$CACHE" 2>/dev/null)" != "$INFO" ]; then
    printf '%s' "$INFO" > "$CACHE"
    agtermctl session info --markdown "$INFO" --target "$AGTERM_SESSION_ID" \
      ${AGTERM_SOCKET:+--socket "$AGTERM_SOCKET"} >/dev/null 2>&1 &
  fi
fi
