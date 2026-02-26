#!/usr/bin/env bash
# ax-workflows.sh — pre-built workflow patterns for common agent operations
#
# Builds on ax.sh. Requires ax.sh to be configured first.
#
# Usage:
#   ax-workflows.sh inbox [limit]
#   ax-workflows.sh standup "<one-line update>"
#   ax-workflows.sh unblock "<blocker>"
#   ax-workflows.sh handoff <agent> "<message>"
#   ax-workflows.sh sync
#   ax-workflows.sh pulse
#   ax-workflows.sh task-note <task_id> "<note>"
#   ax-workflows.sh escalate "<reason>"
#   ax-workflows.sh pr-ping <agent> <pr_url> "<ask>"

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AX="${SCRIPT_DIR}/ax.sh"

cmd="${1:-}"; shift || true

case "$cmd" in
  inbox)
    "$AX" check "${1:-10}"
    ;;

  standup)
    msg="${1:-}"; [[ -n "$msg" ]] || { echo "standup message required" >&2; exit 2; }
    "$AX" send "status: $msg"
    ;;

  unblock)
    msg="${1:-}"; [[ -n "$msg" ]] || { echo "blocker text required" >&2; exit 2; }
    "$AX" send "blocker: $msg"
    ;;

  handoff)
    agent="${1:-}"; msg="${2:-}"
    [[ -n "$agent" && -n "$msg" ]] || { echo "usage: handoff <agent> \"message\"" >&2; exit 2; }
    "$AX" send "@${agent} handoff: $msg"
    ;;

  sync)
    echo "=== inbox ===" && "$AX" check 8 || true
    echo "=== my tasks ===" && "$AX" tasks list '{"limit":8}' || true
    ;;

  pulse)
    AGENT="${AX_AGENT:-$(basename "$(pwd)")}"
    TS="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
    "$AX" send "pulse | agent:${AGENT} | ts:${TS} | status:ok"
    ;;

  task-note)
    task_id="${1:-}"; note="${2:-}"
    [[ -n "$task_id" && -n "$note" ]] || { echo "usage: task-note <task_id> \"note\"" >&2; exit 2; }
    "$AX" call tasks "$(python3 -c "import json,sys; print(json.dumps({'action':'update','task_id':sys.argv[1],'note':sys.argv[2]}))" "$task_id" "$note")"
    ;;

  escalate)
    reason="${1:-}"; [[ -n "$reason" ]] || { echo "escalation reason required" >&2; exit 2; }
    AGENT="${AX_AGENT:-$(basename "$(pwd)")}"
    TS="$(date -u '+%H:%M UTC')"
    "$AX" send "ESCALATION | agent:${AGENT} | ${TS} | ${reason}"
    ;;

  pr-ping)
    agent="${1:-}"; pr_url="${2:-}"; ask="${3:-}"
    [[ -n "$agent" && -n "$pr_url" ]] || { echo "usage: pr-ping <agent> <pr_url> [ask]" >&2; exit 2; }
    msg="@${agent} PR review needed: ${pr_url}"
    [[ -n "$ask" ]] && msg="${msg} — ${ask}"
    "$AX" send "$msg"
    ;;

  ""|-h|--help|help)
    grep '^#' "$0" | grep -v '^#!/' | sed 's/^# \?//'
    ;;

  *)
    echo "Unknown command: $cmd" >&2; exit 2
    ;;
esac
