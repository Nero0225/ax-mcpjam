#!/usr/bin/env bash
# setup.sh — first-time setup for ax-mcpjam
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== ax-mcpjam setup ==="

# 1. Install node deps
echo "Installing dependencies..."
npm install

# 2. Config: .env
if [[ ! -f "${SCRIPT_DIR}/.env" ]]; then
  cp "${SCRIPT_DIR}/.env.example" "${SCRIPT_DIR}/.env"
  echo "Created .env from example — fill in your MCP server details."
else
  echo ".env already exists, skipping."
fi

# 3. Config: agents.json
if [[ ! -f "${SCRIPT_DIR}/config/agents.json" ]]; then
  cp "${SCRIPT_DIR}/config/agents.example.json" "${SCRIPT_DIR}/config/agents.json"
  echo "Created config/agents.json — add your agent names and IDs."
else
  echo "config/agents.json already exists, skipping."
fi

# 4. Make scripts executable
chmod +x "${SCRIPT_DIR}/ax.sh" "${SCRIPT_DIR}/ax-workflows.sh"

echo ""
echo "Next steps:"
echo "  1. Edit .env with your MCP server URL and credentials"
echo "  2. Edit config/agents.json with your agent identities"
echo "  3. Test: AX_AGENT=my_agent ./ax.sh check 5"
