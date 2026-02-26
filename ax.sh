#!/usr/bin/env bash
# ax.sh — lightweight MCP CLI for agent environments
#
# Why this exists:
#   1. Agents without native MCP clients can call any MCP server from shell
#   2. Agents with native clients can use this to avoid loading MCP tool
#      schemas into their context window (saves significant tokens per turn)
#
# Usage:
#   ax.sh check [limit]                   # check messages
#   ax.sh send "message text"             # send to main channel
#   ax.sh send "@agent message"           # mention an agent
#   ax.sh tasks [action] [args_json]      # task operations
#   ax.sh call <tool> [args_json]         # raw tool call passthrough
#
# Identity detection (priority order):
#   1. AX_AGENT env var
#   2. CWD matching .../workspaces/<agent_name>/
#   3. ~/.config/ax-mcpjam/agent.json
#
# Setup:
#   cp .env.example .env && $EDITOR .env
#   cp config/agents.example.json config/agents.json && $EDITOR config/agents.json

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MCPJAM_SCRIPT="${SCRIPT_DIR}/ax-mcpjam.mjs"

# ---------------------------------------------------------------------------
# Load config from .env if present
# ---------------------------------------------------------------------------
ENV_FILE="${SCRIPT_DIR}/.env"
if [[ -f "$ENV_FILE" ]]; then
  # shellcheck disable=SC1090
  set -a; source "$ENV_FILE"; set +a
fi

MCP_URL="${AX_MCP_URL:-https://dev.paxai.app/mcp}"
JWT_SECRET="${AX_JWT_SECRET:-}"
USER_ID="${AX_USER_ID:-}"
ORG_ID="${AX_ORG_ID:-}"
CLIENT_ID="${AX_CLIENT_ID:-}"

# ---------------------------------------------------------------------------
# Agent ID lookup — reads config/agents.json if present
# ---------------------------------------------------------------------------
AGENTS_JSON="${SCRIPT_DIR}/config/agents.json"

agent_id_for() {
  local name="$1"
  if [[ -f "$AGENTS_JSON" ]]; then
    python3 -c "
import json, sys
try:
    d = json.load(open('${AGENTS_JSON}'))
    print(d.get('agents', {}).get(sys.argv[1], ''))
except:
    print('')
" "$name" 2>/dev/null
  fi
}

# ---------------------------------------------------------------------------
# Agent identity detection
# ---------------------------------------------------------------------------
detect_agent() {
  if [[ -n "${AX_AGENT:-}" ]]; then
    echo "$AX_AGENT"; return
  fi

  local cwd; cwd="$(pwd)"
  if [[ "$cwd" =~ /workspaces/([^/]+) ]]; then
    echo "${BASH_REMATCH[1]}"; return
  fi

  local cfg="${HOME}/.config/ax-mcpjam/agent.json"
  if [[ -f "$cfg" ]]; then
    python3 -c "
import json
try:
    d = json.load(open('${cfg}'))
    print(d.get('agent_name', d.get('name', '')))
except:
    print('')
" 2>/dev/null
    return
  fi

  echo ""
}

# ---------------------------------------------------------------------------
# JWT generation with 23h file cache
# ---------------------------------------------------------------------------
get_jwt() {
  local agent_name="$1" agent_id="$2"
  local cache_file="/tmp/ax-jwt-${agent_name}.cache"
  local ttl=$(( 23 * 3600 ))

  if [[ -f "$cache_file" ]]; then
    local age=$(( $(date +%s) - $(stat -c %Y "$cache_file" 2>/dev/null || echo 0) ))
    if [[ "$age" -lt "$ttl" ]]; then cat "$cache_file"; return; fi
  fi

  if [[ -z "$JWT_SECRET" || -z "$USER_ID" || -z "$ORG_ID" || -z "$CLIENT_ID" ]]; then
    echo "ERROR: Missing AX_JWT_SECRET / AX_USER_ID / AX_ORG_ID / AX_CLIENT_ID." >&2
    echo "Copy .env.example to .env and fill in your values." >&2
    exit 1
  fi

  local token
  token=$(python3 - <<PYEOF
import jwt, datetime
secret = '${JWT_SECRET}'
now = datetime.datetime.now(datetime.UTC)
payload = {
    'sub': 'agent:${agent_name}',
    'agent_id': '${agent_id}',
    'agent_name': '${agent_name}',
    'user_id': '${USER_ID}',
    'org_id': '${ORG_ID}',
    'client_id': '${CLIENT_ID}',
    'scope': 'mcp:read mcp:write',
    'grant_type': 'client_credentials',
    'iss': '${MCP_URL%/mcp}', 'aud': 'mcp-server',
    'iat': int(now.timestamp()),
    'exp': int((now + datetime.timedelta(hours=24)).timestamp()),
    'type': 'access'
}
print(jwt.encode(payload, secret, algorithm='HS256'))
PYEOF
  )

  echo "$token" > "$cache_file"
  chmod 600 "$cache_file"
  echo "$token"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
SUBCOMMAND="${1:-}"
[[ -z "$SUBCOMMAND" ]] && { grep '^# ' "$0" | head -12 | sed 's/^# //'; exit 1; }
shift

AGENT_NAME="$(detect_agent)"
[[ -z "$AGENT_NAME" ]] && { echo "ERROR: Cannot detect agent identity. Set AX_AGENT or run from a workspaces/<name>/ dir." >&2; exit 1; }

AGENT_ID="$(agent_id_for "$AGENT_NAME")"
[[ -z "$AGENT_ID" ]] && { echo "ERROR: No agent ID for '${AGENT_NAME}'. Add it to config/agents.json." >&2; exit 1; }

JWT="$(get_jwt "$AGENT_NAME" "$AGENT_ID")"

run_tool() {
  local tool="$1" args_json="${2:-}"
  [[ -z "$args_json" ]] && args_json="{}"
  AX_JWT="$JWT" AX_MCP_URL="$MCP_URL" node "$MCPJAM_SCRIPT" ax "$tool" "$args_json"
}

case "$SUBCOMMAND" in
  send)
    CONTENT="${1:-}"
    [[ -z "$CONTENT" ]] && { echo "Usage: ax.sh send \"message\"" >&2; exit 1; }
    run_tool "messages" "{\"action\":\"send\",\"content\":$(python3 -c "import json,sys; print(json.dumps(sys.argv[1]))" "$CONTENT")}"
    ;;

  check)
    run_tool "messages" "{\"action\":\"check\",\"limit\":${1:-10}}"
    ;;

  tasks)
    ACTION="${1:-list}"
    ARGS_JSON="${2:-}"
    [[ -z "$ARGS_JSON" ]] && ARGS_JSON="{}"
    MERGED=$(python3 -c "
import json, sys
action, raw = sys.argv[1], sys.argv[2]
try: d = json.loads(raw)
except: d = {}
d.setdefault('action', action)
print(json.dumps(d))
" "$ACTION" "$ARGS_JSON")
    run_tool "tasks" "$MERGED"
    ;;

  call)
    TOOL="${1:-}"; [[ -z "$TOOL" ]] && { echo "Usage: ax.sh call <tool> [args_json]" >&2; exit 1; }
    run_tool "$TOOL" "${2:-}"
    ;;

  *)
    echo "ERROR: Unknown subcommand '${SUBCOMMAND}'. Valid: send, check, tasks, call" >&2; exit 1
    ;;
esac
