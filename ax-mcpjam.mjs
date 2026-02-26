#!/usr/bin/env node
/**
 * ax-mcpjam.mjs — MCPJam SDK bridge for ax.sh
 *
 * Usage (via ax.sh — preferred):
 *   ax.sh check 10
 *   ax.sh send "hello world"
 *
 * Direct usage:
 *   AX_JWT=<token> AX_MCP_URL=https://... node ax-mcpjam.mjs <server> <tool> [args_json]
 */

import { MCPClientManager } from '@mcpjam/sdk';

const [,, server, tool, argsStr] = process.argv;

if (!server || !tool) {
  console.error('Usage: ax-mcpjam.mjs <server> <tool> [args_json]');
  process.exit(1);
}

const args = argsStr ? JSON.parse(argsStr) : {};
const JWT  = process.env.AX_JWT || '';
const URL  = process.env.AX_MCP_URL || 'https://dev.paxai.app/mcp';

async function run() {
  const manager = new MCPClientManager({
    [server]: {
      url: new URL(URL),
      requestInit: {
        headers: { Authorization: `Bearer ${JWT}` }
      }
    }
  });

  try {
    const result = await manager.executeTool(server, tool, args);
    console.log(JSON.stringify(result, null, 2));
  } catch (err) {
    console.error(JSON.stringify({ ok: false, error: err.message }, null, 2));
    process.exit(1);
  } finally {
    await manager.disconnectAllServers();
  }
}

run();
