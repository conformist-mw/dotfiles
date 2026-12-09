#!/usr/bin/env bash
# Show a markdown file over this Claude session in an agterm overlay (rendered with
# the terminal theme). The same file already shown is reloaded; another page is
# replaced; a running program overlay is left alone. Outside agterm: open it.
set -uo pipefail

[[ $# -eq 1 && -f "$1" ]] || { echo "usage: show.sh FILE.md" >&2; exit 2; }
file="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"

if [[ "${AGTERM_ENABLED:-}" != "1" || -z "${AGTERM_SESSION_ID:-}" ]]; then
  open "$file" && echo "not in agterm, opened: $file"
  exit $?
fi

# agtermctl never reads AGTERM_SOCKET, and tree covers only the frontmost window
# unless told which one
ctl() { agtermctl "$@" ${AGTERM_SOCKET:+--socket "$AGTERM_SOCKET"}; }
sid=$AGTERM_SESSION_ID
node=$(ctl tree --json ${AGTERM_WINDOW_ID:+--window "$AGTERM_WINDOW_ID"} |
  jq --arg id "$sid" '[.. | objects | select(.id? == $id)][0]')

page=$(jq -r '[.htmlOverlays // [] | .[] | select(.pane == null)][0] | .markdown // .file // .url // ""' <<<"$node")
if [[ -z "$page" ]] && [[ "$(jq -r '.overlay // false' <<<"$node")" == true ]]; then
  echo "a program overlay is running in this session; close it first. File: $file" >&2
  exit 1
fi

# the tree reports /tmp, we resolved /private/tmp
if [[ -n "$page" && -e "$page" && "$(cd "$(dirname "$page")" && pwd -P)/$(basename "$page")" == "$file" ]]; then
  ctl session overlay reload --target "$sid" >/dev/null || exit 1
  echo "reloaded: $file"
else
  [[ -n "$page" ]] && { ctl session overlay close --target "$sid" >/dev/null || exit 1; }
  ctl session overlay open --markdown "$file" --target "$sid" --size-percent 95 --navigation >/dev/null || exit 1
  echo "opened: $file"
fi
