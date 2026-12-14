import { describe, expect, it, vi } from 'vitest';

import { ImprimurApiError, ImprimurClient } from '../src/client.js';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });
}

function clientWith(fetchImpl: typeof fetch, backendUrl = 'https://imprimur-api.example.com'): ImprimurClient {
  return new ImprimurClient({ backendUrl, passphrase: 'letmein', fetchImpl });
}

describe('ImprimurClient', () => {
  it('sends the passphrase as a bearer token', async () => {
    const fetchImpl = vi.fn(async (_url: string | URL, init?: RequestInit) => {
      expect((init?.headers as Record<string, string>).Authorization).toBe('Bearer letmein');
      return jsonResponse([]);
    });
    await clientWith(fetchImpl as unknown as typeof fetch).listFrames();
    expect(fetchImpl).toHaveBeenCalledOnce();
  });

  it('strips a trailing slash from the backend URL', async () => {
    const fetchImpl = vi.fn(async (url: string | URL) => {
      expect(String(url)).toBe('https://imprimur-api.example.com/frames');
      return jsonResponse([]);
    });
    await clientWith(fetchImpl as unknown as typeof fetch, 'https://imprimur-api.example.com/').listFrames();
  });

  it('listFrames parses the returned rows', async () => {
    const rows = [{ id: 1, name: 'Staircase' }];
    const fetchImpl = vi.fn(async () => jsonResponse(rows));
    expect(await clientWith(fetchImpl as unknown as typeof fetch).listFrames()).toEqual(rows);
  });

  it('listFrames throws ImprimurApiError with the server message', async () => {
    const fetchImpl = vi.fn(async () => jsonResponse({ error: 'Unauthorized' }, 401));
    await expect(clientWith(fetchImpl as unknown as typeof fetch).listFrames()).rejects.toMatchObject({
      message: 'Unauthorized',
      status: 401,
    });
  });

  it('sends each call to its route with its method and body', async () => {
    const calls: Array<{ method: string; path: string; body: unknown }> = [];
    const fetchImpl = vi.fn(async (url: string | URL, init?: RequestInit) => {
      const method = init?.method ?? 'GET';
      calls.push({
        method,
        path: new URL(String(url)).pathname,
        body: init?.body === undefined ? undefined : JSON.parse(init.body as string),
      });
      return method === 'DELETE' ? new Response(null, { status: 204 }) : jsonResponse({ id: 1, name: 'X' });
    });
    const client = clientWith(fetchImpl as unknown as typeof fetch);

    await client.addFrame({ name: 'Dog', widthMm: 200, heightMm: 250, unit: 'cm', setId: 2 });
    await client.updateFrame(3, { xMm: 10, yMm: 20 });
    expect(await client.deleteFrame(3)).toBeUndefined();
    await client.removeFramePhoto(3);
    await client.listSets();
    await client.addSet('Wall');
    await client.addSet('Grey', true);
    await client.updateSet(2, { name: 'Hall' });
    await client.updateSet(2, { blackAndWhite: false });
    expect(await client.deleteSet(2)).toBeUndefined();

    expect(calls).toEqual([
      { method: 'POST', path: '/frames', body: { name: 'Dog', widthMm: 200, heightMm: 250, unit: 'cm', setId: 2 } },
      { method: 'PATCH', path: '/frames/3', body: { xMm: 10, yMm: 20 } },
      { method: 'DELETE', path: '/frames/3', body: undefined },
      { method: 'DELETE', path: '/frames/3/photo', body: undefined },
      { method: 'GET', path: '/sets', body: undefined },
      { method: 'POST', path: '/sets', body: { name: 'Wall' } },
      { method: 'POST', path: '/sets', body: { name: 'Grey', blackAndWhite: true } },
      { method: 'PATCH', path: '/sets/2', body: { name: 'Hall' } },
      { method: 'PATCH', path: '/sets/2', body: { blackAndWhite: false } },
      { method: 'DELETE', path: '/sets/2', body: undefined },
    ]);
  });

  it('includes status, URL and body for non-JSON errors', async () => {
    const fetchImpl = vi.fn(async () => new Response('error code: 1042', { status: 404 }));
    const error = await clientWith(fetchImpl as unknown as typeof fetch)
      .addSet('X')
      .catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ImprimurApiError);
    expect((error as ImprimurApiError).status).toBe(404);
    expect((error as ImprimurApiError).message).toContain('Could not add the set.');
    expect((error as ImprimurApiError).message).toContain('error code: 1042');
  });

  it('health is true on 200, false on error status or network failure', async () => {
    expect(await clientWith((async () => jsonResponse({ ok: true })) as unknown as typeof fetch).health()).toBe(true);
    expect(await clientWith((async () => jsonResponse({}, 401)) as unknown as typeof fetch).health()).toBe(false);
    expect(
      await clientWith((async () => {
        throw new Error('down');
      }) as unknown as typeof fetch).health(),
    ).toBe(false);
  });
});
