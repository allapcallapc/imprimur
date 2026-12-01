import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { InMemoryTransport } from '@modelcontextprotocol/sdk/inMemory.js';
import { beforeEach, describe, expect, it } from 'vitest';

import { ImprimurClient } from '../src/client.js';
import { registerImprimurTools } from '../src/tools.js';

/// End-to-end tool tests: a real MCP Client and Server over an in-memory
/// transport pair, with only the HTTP layer (fetch) faked - frames the
/// real tools/call JSON-RPC round trip, zod input validation included.

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
}

function textOf(result: Awaited<ReturnType<Client['callTool']>>): string {
  const content = result.content as Array<{ type: string; text: string }>;
  expect(content[0].type).toBe('text');
  return content[0].text;
}

async function connect(fetchImpl: typeof fetch): Promise<Client> {
  const server = new McpServer({ name: 'imprimur-test', version: '0.0.0' });
  registerImprimurTools(server, new ImprimurClient({ backendUrl: 'https://imprimur-api.example.com', passphrase: 'letmein', fetchImpl }));
  const [clientTransport, serverTransport] = InMemoryTransport.createLinkedPair();
  await server.connect(serverTransport);
  const client = new Client({ name: 'test-client', version: '0.0.0' });
  await client.connect(clientTransport);
  return client;
}

describe('Imprimur MCP tools', () => {
  let client: Client;

  beforeEach(async () => {
    client = await connect((async (url: string | URL, init?: RequestInit) => {
      const method = init?.method ?? 'GET';
      if (new URL(String(url)).pathname !== '/frames') return new Response('not found', { status: 404 });
      if (method === 'POST') {
        const { name } = JSON.parse((init?.body as string) ?? '{}') as { name: string };
        return jsonResponse({ id: 2, name }, 201);
      }
      return jsonResponse([{ id: 1, name: 'Staircase' }]);
    }) as unknown as typeof fetch);
  });

  it('exposes list_frames and add_frame', async () => {
    const { tools } = await client.listTools();
    expect(tools.map((t) => t.name).sort()).toEqual(['add_frame', 'list_frames']);
  });

  it('list_frames returns the backend rows', async () => {
    const result = await client.callTool({ name: 'list_frames', arguments: {} });
    expect(result.isError).toBeFalsy();
    expect(JSON.parse(textOf(result))).toEqual([{ id: 1, name: 'Staircase' }]);
  });

  it('add_frame returns the created row', async () => {
    const result = await client.callTool({ name: 'add_frame', arguments: { name: 'Bedroom' } });
    expect(result.isError).toBeFalsy();
    expect(JSON.parse(textOf(result))).toEqual({ id: 2, name: 'Bedroom' });
  });

  it('add_frame rejects an empty name before reaching the backend', async () => {
    const result = await client.callTool({ name: 'add_frame', arguments: { name: '' } });
    expect(result.isError).toBe(true);
  });

  it('turns backend errors into tool errors', async () => {
    const failing = await connect((async () => jsonResponse({ error: 'Unauthorized' }, 401)) as unknown as typeof fetch);
    const result = await failing.callTool({ name: 'list_frames', arguments: {} });
    expect(result.isError).toBe(true);
    expect(textOf(result)).toBe('Unauthorized (HTTP 401)');
  });

  it('reports non-API errors as plain text', async () => {
    const failing = await connect((async () => {
      throw new Error('network down');
    }) as unknown as typeof fetch);
    const result = await failing.callTool({ name: 'add_frame', arguments: { name: 'X' } });
    expect(result.isError).toBe(true);
    expect(textOf(result)).toContain('network down');
  });
});
