import { Client } from '@modelcontextprotocol/sdk/client/index.js';
import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { InMemoryTransport } from '@modelcontextprotocol/sdk/inMemory.js';
import { beforeEach, describe, expect, it } from 'vitest';

import { ImprimurClient, type Frame, type FrameSet } from '../src/client.js';
import { describeFrame, registerImprimurTools } from '../src/tools.js';

/// End-to-end tool tests: a real MCP Client and Server over an in-memory
/// transport pair, with only the HTTP layer (fetch) faked by a tiny
/// in-memory backend - exercises the real tools/call JSON-RPC round trip,
/// zod input validation and unit conversion included.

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

/** An in-memory backend for /sets and /frames, recording the bodies it got. */
function fakeBackend() {
  const sets: FrameSet[] = [{ id: 1, name: 'Living room wall' }];
  const frames: Frame[] = [
    { id: 2, name: 'Couple', widthMm: 279.4, heightMm: 355.6, unit: 'in', setId: 1, xMm: 0, yMm: 0, openingWidthMm: null, openingHeightMm: null, photoAssignedAt: '2026-12-01T10:00:00.000Z', photoCrop: { zoom: 2, x: 0, y: -0.5 }, blackAndWhite: true },
    { id: 3, name: 'Loose', widthMm: 300, heightMm: 400, unit: 'cm', setId: null, xMm: null, yMm: null, openingWidthMm: 200, openingHeightMm: 300, photoAssignedAt: null },
  ];
  const bodies: Array<{ method: string; path: string; body: Record<string, unknown> }> = [];
  let nextId = 10;

  const fetchImpl = (async (url: string | URL, init?: RequestInit) => {
    const method = init?.method ?? 'GET';
    const parsed = new URL(String(url));
    const path = parsed.pathname;
    const body = init?.body ? (JSON.parse(init.body as string) as Record<string, unknown>) : {};
    bodies.push({ method, path: path + parsed.search, body });
    const [, resource, rawId, sub] = path.split('/');
    const id = Number(rawId);

    if (resource === 'sets') {
      if (method === 'GET') return jsonResponse(sets);
      if (method === 'POST') {
        const set = { id: nextId++, name: body.name as string, blackAndWhite: (body.blackAndWhite as boolean) ?? false };
        sets.push(set);
        return jsonResponse(set, 201);
      }
      if (method === 'PATCH') return jsonResponse({ id, name: 'Hallway', blackAndWhite: false, ...body });
      if (method === 'DELETE') return new Response(null, { status: 204 });
    }
    if (resource === 'photo-history' && method === 'GET') {
      return jsonResponse([
        { id: 7, frameId: 2, assignedAt: '2026-11-01T10:00:00.000Z', removedAt: '2026-12-01T10:00:00.000Z', photoCrop: { zoom: 2, x: 0, y: 0 } },
        { id: 5, frameId: 99, assignedAt: '2026-10-01T10:00:00.000Z', removedAt: '2026-11-01T10:00:00.000Z', photoCrop: null },
      ]);
    }
    if (resource === 'photo-history' && sub === 'restore' && method === 'POST') {
      const current = frames.find((f) => f.id === 2)!;
      return jsonResponse({ ...current, photoAssignedAt: '2026-12-16T10:00:00.000Z', photoCrop: { zoom: 2, x: 0, y: 0 } });
    }
    if (resource === 'frames' && sub === 'photo' && method === 'DELETE') {
      const current = frames.find((f) => f.id === id)!;
      return jsonResponse({ ...current, photoAssignedAt: null });
    }
    if (resource === 'frames') {
      if (method === 'GET') return jsonResponse(frames);
      if (method === 'POST') {
        const frame = { setId: null, xMm: null, yMm: null, openingWidthMm: null, openingHeightMm: null, photoAssignedAt: null, ...body, id: nextId++ } as Frame;
        if (frame.setId !== null && frame.xMm === null) {
          frame.xMm = 500;
          frame.yMm = 0;
        }
        return jsonResponse(frame, 201);
      }
      if (method === 'PATCH') {
        const current = frames.find((f) => f.id === id)!;
        return jsonResponse({ ...current, ...body });
      }
      if (method === 'DELETE') return new Response(null, { status: 204 });
    }
    return jsonResponse({ error: 'Not found' }, 404);
  }) as unknown as typeof fetch;

  return { fetchImpl, bodies };
}

describe('Imprimur MCP tools', () => {
  let client: Client;
  let backend: ReturnType<typeof fakeBackend>;

  beforeEach(async () => {
    backend = fakeBackend();
    client = await connect(backend.fetchImpl);
  });

  async function call(name: string, args: Record<string, unknown> = {}) {
    const result = await client.callTool({ name, arguments: args });
    expect(result.isError, textOf(result)).toBeFalsy();
    return JSON.parse(textOf(result)) as unknown;
  }

  const lastBody = () => backend.bodies[backend.bodies.length - 1];

  it('exposes the set and frame tools', async () => {
    const { tools } = await client.listTools();
    expect(tools.map((t) => t.name).sort()).toEqual([
      'add_frame',
      'add_set',
      'delete_frame',
      'delete_set',
      'list_frames',
      'list_photo_history',
      'list_sets',
      'put_back_photo',
      'remove_frame_photo',
      'rename_set',
      'update_frame',
      'update_set',
    ]);
  });

  it('list_sets nests each set\'s frames, in their own unit, and lists loose frames', async () => {
    expect(await call('list_sets')).toEqual({
      sets: [
        {
          id: 1,
          name: 'Living room wall',
          blackAndWhite: false,
          frames: [
            {
              id: 2, name: 'Couple', unit: 'in', width: 11, height: 14, setId: 1, x: 0, y: 0,
              openingWidth: null, openingHeight: null, photoAssignedAt: '2026-12-01T10:00:00.000Z', photoCropped: true, blackAndWhite: true,
            },
          ],
        },
      ],
      framesWithoutSet: [
        { id: 3, name: 'Loose', unit: 'cm', width: 30, height: 40, setId: null, x: null, y: null, openingWidth: 20, openingHeight: 30, photoAssignedAt: null, photoCropped: false, blackAndWhite: null },
      ],
    });
  });

  it('remove_frame_photo takes the photo out of a frame', async () => {
    expect(await call('remove_frame_photo', { frameId: 2 })).toMatchObject({ id: 2, photoAssignedAt: null });
    expect(lastBody()).toEqual({ method: 'DELETE', path: '/frames/2/photo', body: {} });
  });

  it('list_photo_history lists a frame\'s or a set\'s past photos, with frame names', async () => {
    expect(await call('list_photo_history', { frameId: 2 })).toEqual([
      { id: 7, frameId: 2, frameName: 'Couple', assignedAt: '2026-11-01T10:00:00.000Z', removedAt: '2026-12-01T10:00:00.000Z', cropped: true },
      { id: 5, frameId: 99, frameName: null, assignedAt: '2026-10-01T10:00:00.000Z', removedAt: '2026-11-01T10:00:00.000Z', cropped: false },
    ]);
    expect(backend.bodies.map((b) => b.path)).toContain('/photo-history?frameId=2');
    await call('list_photo_history', { setId: 1 });
    expect(backend.bodies.map((b) => b.path)).toContain('/photo-history?setId=1');

    for (const args of [{}, { frameId: 2, setId: 1 }]) {
      const result = await client.callTool({ name: 'list_photo_history', arguments: args });
      expect(result.isError).toBe(true);
      expect(textOf(result)).toMatch(/either frameId or setId/);
    }
  });

  it('put_back_photo puts a past photo back in its frame', async () => {
    expect(await call('put_back_photo', { historyId: 7 })).toMatchObject({ id: 2, photoAssignedAt: '2026-12-16T10:00:00.000Z', photoCropped: true });
    expect(lastBody()).toEqual({ method: 'POST', path: '/photo-history/7/restore', body: {} });
  });

  it('list_frames describes every frame', async () => {
    const frames = (await call('list_frames')) as Array<{ name: string }>;
    expect(frames.map((f) => f.name)).toEqual(['Couple', 'Loose']);
  });

  it('add_set, update_set and delete_set call the set routes', async () => {
    expect(await call('add_set', { name: 'Hallway' })).toEqual({ id: 10, name: 'Hallway', blackAndWhite: false });
    expect(lastBody().body).toEqual({ name: 'Hallway' });
    expect(await call('add_set', { name: 'Grey', blackAndWhite: true })).toMatchObject({ blackAndWhite: true });
    expect(lastBody().body).toEqual({ name: 'Grey', blackAndWhite: true });
    expect(await call('update_set', { setId: 10, name: 'Stairs' })).toEqual({ id: 10, name: 'Stairs', blackAndWhite: false });
    expect(lastBody()).toEqual({ method: 'PATCH', path: '/sets/10', body: { name: 'Stairs' } });
    expect(await call('update_set', { setId: 10, blackAndWhite: true })).toMatchObject({ blackAndWhite: true });
    expect(lastBody().body).toEqual({ blackAndWhite: true });
    // The older rename_set still works.
    expect(await call('rename_set', { setId: 10, name: 'Hall' })).toMatchObject({ name: 'Hall' });
    expect(lastBody()).toEqual({ method: 'PATCH', path: '/sets/10', body: { name: 'Hall' } });
    expect(await call('delete_set', { setId: 10 })).toEqual({ deleted: 10 });
    expect(lastBody().method).toBe('DELETE');
  });

  it('add_frame converts the size to millimetres and lets the backend place it', async () => {
    const frame = await call('add_frame', { name: 'Dog', width: 8, height: 10, unit: 'in', setId: 1 });

    expect(lastBody().body).toEqual({ name: 'Dog', widthMm: 203.2, heightMm: 254, unit: 'in', setId: 1 });
    expect(frame).toMatchObject({ width: 8, height: 10, unit: 'in', setId: 1, x: 19.69, y: 0 });
  });

  it('add_frame sends an explicit position, and no set by default', async () => {
    await call('add_frame', { name: 'Placed', width: 20, height: 30, unit: 'cm', setId: 1, x: 5, y: 2.5 });
    expect(lastBody().body).toMatchObject({ xMm: 50, yMm: 25 });

    await call('add_frame', { name: 'Loose', width: 20, height: 30, unit: 'cm' });
    expect(lastBody().body).toEqual({ name: 'Loose', widthMm: 200, heightMm: 300, unit: 'cm', setId: null });
  });

  it('add_frame sends the photo opening in millimetres, given together', async () => {
    const frame = await call('add_frame', { name: 'Matted', width: 11, height: 14, unit: 'in', openingWidth: 7.5, openingHeight: 9.5 });
    const sent = lastBody().body;
    expect(sent.openingWidthMm).toBeCloseTo(190.5);
    expect(sent.openingHeightMm).toBeCloseTo(241.3);
    expect(frame).toMatchObject({ openingWidth: 7.5, openingHeight: 9.5 });

    const half = await client.callTool({
      name: 'add_frame',
      arguments: { name: 'Half', width: 11, height: 14, unit: 'in', openingWidth: 7.5 },
    });
    expect(half.isError).toBe(true);
    expect(textOf(half)).toContain('go together');
  });

  it('update_frame sets the opening in the frame\'s unit, or clears it', async () => {
    await call('update_frame', { frameId: 3, openingWidth: 21, openingHeight: 29.7 });
    expect(lastBody().body).toEqual({ openingWidthMm: 210, openingHeightMm: 297 });

    await call('update_frame', { frameId: 3, openingWidth: null, openingHeight: null });
    expect(lastBody().body).toEqual({ openingWidthMm: null, openingHeightMm: null });

    const before = lastBody();
    const mixed = await client.callTool({ name: 'update_frame', arguments: { frameId: 3, openingWidth: null, openingHeight: 8 } });
    expect(mixed.isError).toBe(true);
    expect(textOf(mixed)).toContain('go together');
    expect(lastBody()).toBe(before); // Refused before reaching the backend.
  });

  it('add_frame refuses a position without a set', async () => {
    const result = await client.callTool({
      name: 'add_frame',
      arguments: { name: 'Loose', width: 20, height: 30, unit: 'cm', x: 5 },
    });
    expect(result.isError).toBe(true);
    expect(textOf(result)).toContain('x/y need a setId');
  });

  it('add_frame and update_frame choose black and white, colour, or as its set', async () => {
    expect(await call('add_frame', { name: 'Grey', width: 5, height: 7, unit: 'in', blackAndWhite: true })).toMatchObject({ blackAndWhite: true });
    expect(lastBody().body).toMatchObject({ blackAndWhite: true });
    await call('add_frame', { name: 'Plain', width: 5, height: 7, unit: 'in' });
    expect(lastBody().body).not.toHaveProperty('blackAndWhite');

    expect(await call('update_frame', { frameId: 2, blackAndWhite: false })).toMatchObject({ blackAndWhite: false });
    expect(lastBody()).toEqual({ method: 'PATCH', path: '/frames/2', body: { blackAndWhite: false } });
    expect(await call('update_frame', { frameId: 2, blackAndWhite: null })).toMatchObject({ blackAndWhite: null });
    expect(lastBody().body).toEqual({ blackAndWhite: null });
  });

  it('update_frame uses the frame\'s own unit when none is given', async () => {
    const frame = await call('update_frame', { frameId: 3, x: 10, y: 5, setId: 1 });

    expect(lastBody()).toEqual({ method: 'PATCH', path: '/frames/3', body: { setId: 1, xMm: 100, yMm: 50 } });
    expect(frame).toMatchObject({ unit: 'cm', x: 10, y: 5 });
  });

  it('update_frame converts with the given unit and sends only what changed', async () => {
    await call('update_frame', { frameId: 2, name: 'Wedding', width: 30, unit: 'cm' });
    expect(lastBody().body).toEqual({ name: 'Wedding', unit: 'cm', widthMm: 300 });

    await call('update_frame', { frameId: 2, setId: null });
    expect(lastBody().body).toEqual({ setId: null });
  });

  it('update_frame reports an unknown frame', async () => {
    const result = await client.callTool({ name: 'update_frame', arguments: { frameId: 99, x: 1 } });
    expect(result.isError).toBe(true);
    expect(textOf(result)).toContain('Frame 99 does not exist.');
  });

  it('delete_frame deletes the frame', async () => {
    expect(await call('delete_frame', { frameId: 3 })).toEqual({ deleted: 3 });
    expect(lastBody()).toEqual({ method: 'DELETE', path: '/frames/3', body: {} });
  });

  it('rejects invalid input before reaching the backend', async () => {
    for (const [name, args] of [
      ['add_set', { name: '' }],
      ['add_frame', { name: 'X', width: 0, height: 10, unit: 'in' }],
      ['add_frame', { name: 'X', width: 10, height: 10, unit: 'mm' }],
      ['update_frame', { frameId: 2, x: -1 }],
    ] as const) {
      const result = await client.callTool({ name, arguments: args });
      expect(result.isError, name).toBe(true);
    }
    expect(backend.bodies).toEqual([]);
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
    const result = await failing.callTool({ name: 'add_set', arguments: { name: 'X' } });
    expect(result.isError).toBe(true);
    expect(textOf(result)).toContain('network down');
  });
});

describe('describeFrame', () => {
  it('rounds lengths to two decimals in the frame\'s unit', () => {
    expect(
      describeFrame({
        id: 1, name: 'A', widthMm: 100, heightMm: 127, unit: 'in', setId: 2, xMm: 12.7, yMm: 0,
        openingWidthMm: 76.2, openingHeightMm: 101.6, photoAssignedAt: null,
      }),
    ).toEqual({
      id: 1, name: 'A', unit: 'in', width: 3.94, height: 5, setId: 2, x: 0.5, y: 0,
      openingWidth: 3, openingHeight: 4, photoAssignedAt: null, photoCropped: false, blackAndWhite: null,
    });
  });
});
