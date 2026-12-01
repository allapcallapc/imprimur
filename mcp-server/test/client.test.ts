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

  it('addFrame POSTs the name and returns the created row', async () => {
    const fetchImpl = vi.fn(async (_url: string | URL, init?: RequestInit) => {
      expect(init?.method).toBe('POST');
      expect(JSON.parse(init?.body as string)).toEqual({ name: 'Bedroom' });
      return jsonResponse({ id: 2, name: 'Bedroom' }, 201);
    });
    expect(await clientWith(fetchImpl as unknown as typeof fetch).addFrame('Bedroom')).toEqual({
      id: 2,
      name: 'Bedroom',
    });
  });

  it('addFrame includes status, URL and body for non-JSON errors', async () => {
    const fetchImpl = vi.fn(async () => new Response('error code: 1042', { status: 404 }));
    const error = await clientWith(fetchImpl as unknown as typeof fetch)
      .addFrame('X')
      .catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ImprimurApiError);
    expect((error as ImprimurApiError).status).toBe(404);
    expect((error as ImprimurApiError).message).toContain('Could not add the frame.');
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
