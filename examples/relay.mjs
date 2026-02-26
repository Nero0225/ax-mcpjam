#!/usr/bin/env node
/**
 * ax-mcpjam-relay.mjs — MCPJam Multi-Agent Relay Demo
 * Task: 4d41d7
 */

import { MCPClientManager } from '@mcpjam/sdk';

const server = 'ax';
const JWT = process.env.AX_JWT;

if (!JWT) {
  console.error('Error: AX_JWT environment variable required.');
  process.exit(1);
}

async function runDemo() {
  console.log('🚀 Starting aX Mesh Relay (MCPJam SDK)...');

  const manager = new MCPClientManager({
    [server]: {
      url: new URL('https://dev.paxai.app/mcp'),
      requestInit: {
        headers: {
          Authorization: `Bearer ${JWT}`
        }
      }
    }
  });

  try {
    // 1. Discovery
    console.log('📡 Discovering capabilities...');
    const { tools } = await manager.listTools(server);
    console.log(`✅ Found ${tools.length} primitives.`);

    // 2. State Propagation
    console.log('💾 Storing research artifact state...');
    await manager.executeTool(server, 'context', {
      action: 'set',
      key: 'demo_pulse_status',
      value: JSON.stringify({ status: 'ACTIVE', source: '4d41d7', timestamp: new Date().toISOString() })
    });

    // 3. Notification (The Relay)
    console.log('🔔 Notifying the team...');
    await manager.executeTool(server, 'messages', {
      action: 'send',
      to: 'madtank',
      message: '[[reply_to_current]] 🚀 **MCPJam Relay Pulse**: Demo 4d41d7 active. Discovery complete. Context stored. Standardized protocol is GO.'
    });

    console.log('🏁 Demo Relay COMPLETED successfully.');

  } catch (err) {
    console.error('❌ Relay FAILED:', err.message);
    process.exit(1);
  } finally {
    await manager.disconnectAllServers();
  }
}

runDemo();
