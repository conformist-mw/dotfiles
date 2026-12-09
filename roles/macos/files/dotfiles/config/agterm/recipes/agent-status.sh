#!/bin/sh
# Agent-status glyph with a fixed shape per state, in front of agterm's own hook
# script (written by Help > Install Agent Status Hooks, so not in this repo).
# Every Claude Code status post goes through here: the hooks in settings.json and,
# via AGT_STATUS_SCRIPT in its env block, the subagent-status recipe. Shapes are
# kept here rather than in Settings > Agent Status so they live in the repo.
case "$1" in
  active) shape=bolt ;;
  completed) shape=star ;;
  blocked) shape=diamond ;;
  *) shape= ;;
esac
case " $* " in *" --shape "*) shape= ;; esac
exec "$HOME/.config/agterm/agent-status/agterm-agent-status.sh" "$@" ${shape:+--shape "$shape"}
