// Runs the real Worker (via `wrangler dev`) against a real local D1
// database and frames the HTTP API end-to-end - the same checks that
// were manually verified with curl during development, now automated.
//
// This deliberately does NOT use @cloudflare/vitest-pool-workers: the
// version available at the time this was written (0.22.0) has a
// meaningfully different config API than the widely-circulated examples
// (`defineWorkersConfig`/the `/config` subpath don't exist in this
// version's package exports - confirmed by inspecting the installed
// package directly), and the migration path for that API was still
// visibly in flux upstream. Spawning the actual `wrangler dev` process and
// hitting it over HTTP is slower to start but depends on nothing but the
// same two `wrangler` commands a human runs locally (see
// package.json's `dev`/`migrate:local` scripts) - much more stable ground
// to test against.
import { execFileSync } from "node:child_process";
import { spawn, type ChildProcess } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { afterAll, beforeAll, describe, expect, test } from "vitest";

const BACKEND_DIR = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "..",
);
const PORT = 28787;
const BASE_URL = `http://127.0.0.1:${PORT}`;
const PASSPHRASE = "test-passphrase";

let persistDir: string;
let worker: ChildProcess;

function authHeaders(): Record<string, string> {
  return {
    Authorization: `Bearer ${PASSPHRASE}`,
    "Content-Type": "application/json",
  };
}

interface FrameJson {
  id: number;
  name: string;
  widthMm: number;
  heightMm: number;
  unit: "in" | "cm";
  setId: number | null;
  xMm: number | null;
  yMm: number | null;
  openingWidthMm: number | null;
  openingHeightMm: number | null;
  photoAssignedAt: string | null;
  photoCrop: { zoom: number; x: number; y: number } | null;
  blackAndWhite: boolean | null;
}

interface SetJson {
  id: number;
  name: string;
  blackAndWhite: boolean;
}

async function api(
  method: string,
  route: string,
  body?: unknown,
): Promise<Response> {
  return fetch(`${BASE_URL}${route}`, {
    method,
    headers: authHeaders(),
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

async function createSet(name: string): Promise<SetJson> {
  const res = await api("POST", "/sets", { name });
  expect(res.status).toBe(201);
  return json<SetJson>(res);
}

async function createFrame(body: Record<string, unknown>): Promise<FrameJson> {
  const res = await api("POST", "/frames", {
    widthMm: 203.2,
    heightMm: 254,
    ...body,
  });
  expect(res.status).toBe(201);
  return json<FrameJson>(res);
}

async function listFrames(): Promise<FrameJson[]> {
  return json<FrameJson[]>(await api("GET", "/frames"));
}

async function json<T>(res: Response): Promise<T> {
  return (await res.json()) as T;
}

async function waitUntilReady(timeoutMs = 20_000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(`${BASE_URL}/health`, {
        headers: authHeaders(),
      });
      if (res.status === 200) return;
    } catch {
      // Not listening yet - keep polling.
    }
    await new Promise((resolve) => setTimeout(resolve, 300));
  }
  throw new Error("wrangler dev did not become ready in time");
}

beforeAll(async () => {
  persistDir = mkdtempSync(path.join(tmpdir(), "imprimur-backend-test-"));

  execFileSync(
    "npx",
    [
      "wrangler",
      "d1",
      "migrations",
      "apply",
      "DB",
      "--local",
      "--persist-to",
      persistDir,
    ],
    { cwd: BACKEND_DIR, stdio: "pipe" },
  );

  // `detached: true` puts the process in its own group so the cleanup
  // below can kill it *and* the workerd child it spawns - plain
  // `worker.kill()` only signals the immediate `npx` process and reliably
  // leaves workerd running in the background.
  worker = spawn(
    "npx",
    [
      "wrangler",
      "dev",
      "--port",
      String(PORT),
      "--persist-to",
      persistDir,
      "--var",
      `API_PASSPHRASE:${PASSPHRASE}`,
    ],
    { cwd: BACKEND_DIR, stdio: "ignore", detached: true },
  );

  await waitUntilReady();
}, 30_000);

afterAll(() => {
  if (worker?.pid) {
    try {
      process.kill(-worker.pid, "SIGKILL");
    } catch {
      // Already gone, or the group kill isn't supported here - fall back
      // to signalling just the process we have a handle on.
      worker.kill("SIGKILL");
    }
  }
  try {
    rmSync(persistDir, { recursive: true, force: true });
  } catch {
    // Best-effort cleanup - not worth failing the suite over.
  }
});

describe("auth", () => {
  test("rejects requests with no Authorization header", async () => {
    const res = await fetch(`${BASE_URL}/health`);
    expect(res.status).toBe(401);
  });

  test("rejects a wrong passphrase", async () => {
    const res = await fetch(`${BASE_URL}/health`, {
      headers: { Authorization: "Bearer wrong" },
    });
    expect(res.status).toBe(401);
    expect(await json<{ code: string }>(res)).toMatchObject({ code: "unauthorized" });
  });

  test("accepts the right passphrase", async () => {
    const res = await fetch(`${BASE_URL}/health`, { headers: authHeaders() });
    expect(res.status).toBe(200);
    expect(await res.json()).toEqual({ ok: true, app: "imprimur" });
  });
});

describe("sets", () => {
  test("creates, lists (sorted by name), renames and deletes sets", async () => {
    const b = await createSet("  Bedroom  ");
    const a = await createSet("living room wall");
    expect(b.name).toBe("Bedroom");

    let sets = await json<SetJson[]>(await api("GET", "/sets"));
    const names = sets.map((s) => s.name);
    expect(names.indexOf("Bedroom")).toBeLessThan(names.indexOf("living room wall"));

    const renamed = await api("PATCH", `/sets/${a.id}`, { name: "Hallway" });
    expect(renamed.status).toBe(200);
    expect(await json<SetJson>(renamed)).toEqual({ id: a.id, name: "Hallway", blackAndWhite: false });

    expect((await api("DELETE", `/sets/${b.id}`)).status).toBe(204);
    sets = await json<SetJson[]>(await api("GET", "/sets"));
    expect(sets.some((s) => s.id === b.id)).toBe(false);
  });

  test("rejects an empty or too long name", async () => {
    expect((await api("POST", "/sets", { name: "  " })).status).toBe(400);
    expect((await api("POST", "/sets", { name: "x".repeat(101) })).status).toBe(400);
  });

  test("404s on a set that does not exist", async () => {
    expect((await api("PATCH", "/sets/999999", { name: "x" })).status).toBe(404);
    expect((await api("DELETE", "/sets/999999")).status).toBe(404);
    expect((await api("DELETE", "/sets/abc")).status).toBe(404);
    // A code the app can show in the user's language, next to the text.
    expect(await json(await api("DELETE", "/sets/999999"))).toEqual({
      error: "Set not found.",
      code: "set_not_found",
    });
  });

  test("names a missing set with a code when a frame is put in it", async () => {
    const res = await api("POST", "/frames", { name: "x", widthMm: 100, heightMm: 100, setId: 999999 });
    expect(res.status).toBe(400);
    expect(await json(res)).toMatchObject({ code: "set_not_found" });
  });

  test("names a too-long name with a code", async () => {
    const res = await api("POST", "/sets", { name: "x".repeat(101) });
    expect(await json(res)).toEqual({ error: "Name must be at most 100 characters.", code: "name_too_long" });
  });

  test("a plain validation error has no code", async () => {
    const res = await api("POST", "/sets", { name: "  " });
    expect(await json(res)).toEqual({ error: "Name must not be empty." });
  });

  test("deleting a set keeps its frames, unassigned", async () => {
    const set = await createSet("Temporary");
    const frame = await createFrame({ name: "Kept", setId: set.id });
    expect(frame.setId).toBe(set.id);

    expect((await api("DELETE", `/sets/${set.id}`)).status).toBe(204);

    const after = (await listFrames()).find((f) => f.id === frame.id)!;
    expect(after.setId).toBeNull();
    expect(after.xMm).toBeNull();
    expect(after.yMm).toBeNull();
  });
});

describe("frames", () => {
  test("adds and lists frames, sorted by name", async () => {
    for (const name of ["Staircase", "living room"]) {
      const created = await createFrame({ name: `  ${name}  ` });
      expect(created.name).toBe(name);
      expect(typeof created.id).toBe("number");
    }

    const names = (await listFrames()).map((f) => f.name);
    expect(names.indexOf("living room")).toBeLessThan(names.indexOf("Staircase"));
  });

  test("stores size and unit, defaulting to inches, with no set", async () => {
    const frame = await createFrame({ name: "Sized", widthMm: 127, heightMm: 177.8 });
    expect(frame).toMatchObject({
      widthMm: 127,
      heightMm: 177.8,
      unit: "in",
      setId: null,
      xMm: null,
      yMm: null,
    });
    const cm = await createFrame({ name: "Metric", widthMm: 300, heightMm: 400, unit: "cm" });
    expect(cm.unit).toBe("cm");
  });

  test("places a frame added to a set without a position to the right of the others", async () => {
    const set = await createSet("Auto place");
    const first = await createFrame({ name: "First", setId: set.id });
    expect(first).toMatchObject({ xMm: 0, yMm: 0 });
    const second = await createFrame({ name: "Second", setId: set.id, widthMm: 100 });
    expect(second.xMm).toBeCloseTo(203.2 + 50);
    expect(second.yMm).toBe(0);
    const placed = await createFrame({ name: "Placed", setId: set.id, xMm: 10, yMm: 20 });
    expect(placed).toMatchObject({ xMm: 10, yMm: 20 });
    const onlyX = await createFrame({ name: "Only x", setId: set.id, xMm: 30 });
    expect(onlyX).toMatchObject({ xMm: 30, yMm: 0 });
  });

  test("updates a frame: rename, resize, move, reassign and unassign", async () => {
    const setA = await createSet("Set A");
    const setB = await createSet("Set B");
    await createFrame({ name: "B occupant", setId: setB.id, widthMm: 300 });
    const frame = await createFrame({ name: "Mover", setId: setA.id });

    let res = await api("PATCH", `/frames/${frame.id}`, {
      name: "Moved",
      widthMm: 280,
      unit: "cm",
      xMm: 120.5,
      yMm: 40,
    });
    expect(res.status).toBe(200);
    expect(await json<FrameJson>(res)).toMatchObject({
      name: "Moved",
      widthMm: 280,
      heightMm: 254,
      unit: "cm",
      setId: setA.id,
      xMm: 120.5,
      yMm: 40,
    });

    // Changing only the name keeps the position.
    res = await api("PATCH", `/frames/${frame.id}`, { name: "Still here" });
    expect(await json<FrameJson>(res)).toMatchObject({ xMm: 120.5, yMm: 40 });

    // Moving to another set without a position auto-places it there.
    res = await api("PATCH", `/frames/${frame.id}`, { setId: setB.id });
    expect(await json<FrameJson>(res)).toMatchObject({ setId: setB.id, xMm: 350, yMm: 0 });

    res = await api("PATCH", `/frames/${frame.id}`, { setId: null });
    expect(await json<FrameJson>(res)).toMatchObject({ setId: null, xMm: null, yMm: null });
  });

  test("deletes a frame", async () => {
    const frame = await createFrame({ name: "Doomed" });
    expect((await api("DELETE", `/frames/${frame.id}`)).status).toBe(204);
    expect((await listFrames()).some((f) => f.id === frame.id)).toBe(false);
    expect((await api("DELETE", `/frames/${frame.id}`)).status).toBe(404);
  });

  test("rejects invalid frames", async () => {
    const invalid: Record<string, unknown>[] = [
      { name: "   ", widthMm: 100, heightMm: 100 },
      { name: "x".repeat(101), widthMm: 100, heightMm: 100 },
      { name: "No size" },
      { name: "Zero", widthMm: 0, heightMm: 100 },
      { name: "Huge", widthMm: 100, heightMm: 3001 },
      { name: "Text", widthMm: "100", heightMm: 100 },
      { name: "Unit", widthMm: 100, heightMm: 100, unit: "mm" },
      { name: "No such set", widthMm: 100, heightMm: 100, setId: 999999 },
      { name: "Position without set", widthMm: 100, heightMm: 100, xMm: 10, yMm: 10 },
    ];
    for (const body of invalid) {
      const res = await api("POST", "/frames", body);
      expect(res.status, JSON.stringify(body)).toBe(400);
    }
  });

  test("rejects an invalid position or set on update, and 404s a missing frame", async () => {
    const set = await createSet("Bounds");
    const frame = await createFrame({ name: "Bounded", setId: set.id });
    expect((await api("PATCH", `/frames/${frame.id}`, { xMm: -5 })).status).toBe(400);
    expect((await api("PATCH", `/frames/${frame.id}`, { setId: 999999 })).status).toBe(400);
    expect((await api("PATCH", "/frames/999999", { name: "x" })).status).toBe(404);
  });

  test("rejects a body that isn't JSON", async () => {
    const res = await fetch(`${BASE_URL}/frames`, {
      method: "POST",
      headers: authHeaders(),
      body: "not json",
    });
    expect(res.status).toBe(400);
  });
});

// Smallest valid-looking headers for each accepted format: the backend only
// sniffs the first bytes, it doesn't decode the image.
const JPEG = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0, 0x10, 0x4a, 0x46, 0x49, 0x46, 0, 1]);
const PNG = new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0x0d]);
/** An ISO media file header (ftyp box) with these brands, e.g. HEIC/AVIF. */
function ftyp(major: string, ...compatible: string[]): Uint8Array {
  const text = new TextEncoder().encode(`ftyp${major}\0\0\0\0${compatible.join("")}`);
  return new Uint8Array([0, 0, 0, 4 + text.length, ...text]);
}
const HEIC = ftyp("heic", "mif1", "heic");
// Many phones write HEIC with the generic major brand.
const HEIC_MIF1 = ftyp("mif1", "mif1", "heic");
const AVIF = ftyp("avif", "avif", "mif1", "miaf");
const AVIF_MIF1 = ftyp("mif1", "avif", "mif1", "miaf");

function putPhoto(frameId: number, bytes: Uint8Array): Promise<Response> {
  return fetch(`${BASE_URL}/frames/${frameId}/photo`, {
    method: "PUT",
    // A wrong declared type on purpose: the backend goes by the bytes.
    headers: { Authorization: `Bearer ${PASSPHRASE}`, "Content-Type": "application/octet-stream" },
    body: bytes,
  });
}

async function getPhoto(frameId: number): Promise<Response> {
  return fetch(`${BASE_URL}/frames/${frameId}/photo`, {
    headers: { Authorization: `Bearer ${PASSPHRASE}` },
  });
}

describe("photo openings", () => {
  test("a frame has no opening until one is given", async () => {
    const frame = await createFrame({ name: "No opening" });
    expect(frame).toMatchObject({ openingWidthMm: null, openingHeightMm: null });
  });

  test("stores an opening, keeps it through other edits, and clears it", async () => {
    const frame = await createFrame({ name: "Matted", openingWidthMm: 127, openingHeightMm: 177.8 });
    expect(frame).toMatchObject({ openingWidthMm: 127, openingHeightMm: 177.8 });

    const renamed = await json<FrameJson>(await api("PATCH", `/frames/${frame.id}`, { name: "Renamed" }));
    expect(renamed).toMatchObject({ openingWidthMm: 127, openingHeightMm: 177.8 });

    const changed = await json<FrameJson>(
      await api("PATCH", `/frames/${frame.id}`, { openingWidthMm: 100, openingHeightMm: 150 }),
    );
    expect(changed).toMatchObject({ openingWidthMm: 100, openingHeightMm: 150 });

    const cleared = await json<FrameJson>(
      await api("PATCH", `/frames/${frame.id}`, { openingWidthMm: null, openingHeightMm: null }),
    );
    expect(cleared).toMatchObject({ openingWidthMm: null, openingHeightMm: null });
  });

  test("the opening can be the whole frame, not larger", async () => {
    const full = await createFrame({ name: "Full", openingWidthMm: 203.2, openingHeightMm: 254 });
    expect(full.openingWidthMm).toBe(203.2);

    const res = await api("POST", "/frames", {
      name: "Too big",
      widthMm: 200,
      heightMm: 250,
      openingWidthMm: 201,
      openingHeightMm: 100,
    });
    expect(res.status).toBe(400);
    expect(await json(res)).toMatchObject({ code: "opening_too_large" });
  });

  test("a smaller outer size must still hold the opening", async () => {
    const frame = await createFrame({ name: "Shrunk", openingWidthMm: 150, openingHeightMm: 200 });
    const res = await api("PATCH", `/frames/${frame.id}`, { widthMm: 140 });
    expect(res.status).toBe(400);
    expect(await json(res)).toMatchObject({ code: "opening_too_large" });
    // Shrinking both together works.
    const both = await api("PATCH", `/frames/${frame.id}`, {
      widthMm: 140,
      openingWidthMm: 120,
      openingHeightMm: 200,
    });
    expect(both.status).toBe(200);
  });

  test("an opening a hair over the frame (rounding) is the whole frame", async () => {
    const frame = await createFrame({ name: "Rounded", widthMm: 83.8, heightMm: 100 });
    const res = await api("PATCH", `/frames/${frame.id}`, { openingWidthMm: 8.38 * 10, openingHeightMm: 100.005 });
    expect(res.status).toBe(200);
    expect(await json(res)).toMatchObject({ openingWidthMm: 83.8, openingHeightMm: 100 });
    // 255 mm is shown as 10.04 in; typed back, that is 255.016 mm.
    const shown = await createFrame({ name: "Shown", widthMm: 255, heightMm: 100 });
    const typed = await api("PATCH", `/frames/${shown.id}`, { openingWidthMm: 10.04 * 25.4, openingHeightMm: 100 });
    expect(typed.status).toBe(200);
    expect(await json(typed)).toMatchObject({ openingWidthMm: 255 });
    // More than rounding is still too large.
    const over = await api("PATCH", `/frames/${shown.id}`, { openingWidthMm: 255.3, openingHeightMm: 100 });
    expect(over.status).toBe(400);
  });

  test("a move or rename leaves the size and opening as they are", async () => {
    const set = await json<{ id: number }>(await api("POST", "/sets", { name: "Wall" }));
    const frame = await createFrame({ name: "Kept", widthMm: 200, heightMm: 250, openingWidthMm: 150, openingHeightMm: 200 });
    const moved = await api("PATCH", `/frames/${frame.id}`, { setId: set.id, xMm: 10, yMm: 20 });
    expect(moved.status).toBe(200);
    const renamed = await api("PATCH", `/frames/${frame.id}`, { name: "Renamed" });
    expect(await json(renamed)).toMatchObject({
      name: "Renamed", setId: set.id, xMm: 10, yMm: 20,
      widthMm: 200, heightMm: 250, openingWidthMm: 150, openingHeightMm: 200,
    });
    const empty = await api("PATCH", `/frames/${frame.id}`, {});
    expect(await json(empty)).toMatchObject({ name: "Renamed", openingWidthMm: 150 });
  });

  test("width and height of the opening go together", async () => {
    const invalid = [
      { openingWidthMm: 100 },
      { openingWidthMm: 100, openingHeightMm: null },
      { openingWidthMm: 0, openingHeightMm: 100 },
      { openingWidthMm: "100", openingHeightMm: 100 },
    ];
    for (const opening of invalid) {
      const res = await api("POST", "/frames", { name: "Bad", widthMm: 200, heightMm: 250, ...opening });
      expect(res.status, JSON.stringify(opening)).toBe(400);
    }
  });
});

describe("photos", () => {
  test("a new frame has no photo", async () => {
    const frame = await createFrame({ name: "Empty" });
    expect(frame.photoAssignedAt).toBeNull();
    expect((await getPhoto(frame.id)).status).toBe(404);
  });

  test("assigns, replaces and removes a frame's photo", async () => {
    const frame = await createFrame({ name: "Photo" });

    const put = await putPhoto(frame.id, JPEG);
    expect(put.status).toBe(200);
    const withPhoto = await json<FrameJson>(put);
    expect(withPhoto.photoAssignedAt).toMatch(/^\d{4}-\d\d-\d\dT[\d:.]+Z$/);
    expect((await listFrames()).find((f) => f.id === frame.id)?.photoAssignedAt).toBe(
      withPhoto.photoAssignedAt,
    );

    let photo = await getPhoto(frame.id);
    expect(photo.status).toBe(200);
    expect(photo.headers.get("Content-Type")).toBe("image/jpeg");
    expect(photo.headers.get("X-Photo-Assigned-At")).toBe(withPhoto.photoAssignedAt);
    expect(new Uint8Array(await photo.arrayBuffer())).toEqual(JPEG);

    const replaced = await json<FrameJson>(await putPhoto(frame.id, PNG));
    expect(replaced.photoAssignedAt).not.toBe(withPhoto.photoAssignedAt);
    photo = await getPhoto(frame.id);
    expect(photo.headers.get("Content-Type")).toBe("image/png");
    expect(new Uint8Array(await photo.arrayBuffer())).toEqual(PNG);

    // Editing the frame keeps its photo.
    const renamed = await json<FrameJson>(await api("PATCH", `/frames/${frame.id}`, { name: "Renamed" }));
    expect(renamed.photoAssignedAt).toBe(replaced.photoAssignedAt);

    const removed = await api("DELETE", `/frames/${frame.id}/photo`);
    expect(removed.status).toBe(200);
    expect((await json<FrameJson>(removed)).photoAssignedAt).toBeNull();
    expect((await getPhoto(frame.id)).status).toBe(404);
    // Removing it again is a no-op.
    expect((await api("DELETE", `/frames/${frame.id}/photo`)).status).toBe(200);
  });

  test("rejects HEIC with a clear message, since the app can't show it everywhere", async () => {
    const frame = await createFrame({ name: "Heic" });
    const res = await putPhoto(frame.id, HEIC);
    expect(res.status).toBe(400);
    const body = await json<{ error: string; code: string }>(res);
    expect(body.error).toMatch(/HEIC/);
    expect(body.code).toBe("photo_heic");
    expect((await getPhoto(frame.id)).status).toBe(404);
  });

  test("tells HEIC apart from AVIF, which shares its generic brands", async () => {
    const frame = await createFrame({ name: "Brands" });
    const error = async (bytes: Uint8Array) => (await json<{ error: string }>(await putPhoto(frame.id, bytes))).error;
    expect(await error(HEIC_MIF1)).toMatch(/HEIC/);
    expect(await error(AVIF)).toMatch(/JPEG, PNG or WebP/);
    expect(await error(AVIF_MIF1)).toMatch(/JPEG, PNG or WebP/);
    const avif = await json<{ code: string }>(await putPhoto(frame.id, AVIF));
    expect(avif.code).toBe("photo_unsupported");
  });

  test("refuses an upload that doesn't state its size", async () => {
    const frame = await createFrame({ name: "Chunked" });
    // A streamed body is sent chunked, without Content-Length.
    const body = new ReadableStream({
      start(controller) {
        controller.enqueue(JPEG);
        controller.close();
      },
    });
    const res = await fetch(`${BASE_URL}/frames/${frame.id}/photo`, {
      method: "PUT",
      headers: { Authorization: `Bearer ${PASSPHRASE}` },
      body,
      duplex: "half",
    } as RequestInit);
    expect(res.status).toBe(411);
  });

  test("rejects a file that isn't an image, and an empty one", async () => {
    const frame = await createFrame({ name: "Not an image" });
    expect((await putPhoto(frame.id, new TextEncoder().encode("hello, world"))).status).toBe(400);
    expect((await putPhoto(frame.id, new Uint8Array())).status).toBe(400);
    expect((await getPhoto(frame.id)).status).toBe(404);
  });

  test("rejects a photo over the size limit", async () => {
    const frame = await createFrame({ name: "Too big" });
    const big = new Uint8Array(25 * 1024 * 1024 + 1);
    big.set(JPEG);
    const res = await putPhoto(frame.id, big);
    expect(res.status).toBe(413);
    expect(await json(res)).toMatchObject({ code: "photo_too_large" });
  });

  test("404s photos of a missing frame", async () => {
    expect((await putPhoto(999999, JPEG)).status).toBe(404);
    expect((await getPhoto(999999)).status).toBe(404);
    expect((await api("DELETE", "/frames/999999/photo")).status).toBe(404);
    expect(await json(await getPhoto(999999))).toMatchObject({ code: "frame_not_found" });
  });

  test("deleting a frame deletes its photo", async () => {
    const frame = await createFrame({ name: "Gone" });
    await putPhoto(frame.id, JPEG);
    expect((await api("DELETE", `/frames/${frame.id}`)).status).toBe(204);
    expect((await getPhoto(frame.id)).status).toBe(404);
  });
});

describe("photo crops", () => {
  async function framedPhoto(name: string): Promise<FrameJson> {
    const frame = await createFrame({ name });
    return json<FrameJson>(await putPhoto(frame.id, JPEG));
  }

  function crop(frame: FrameJson, photoCrop: unknown, photoAssignedAt = frame.photoAssignedAt) {
    return api("PATCH", `/frames/${frame.id}`, { photoCrop, photoAssignedAt });
  }

  test("a photo starts uncropped", async () => {
    const frame = await framedPhoto("Fresh");
    expect(frame.photoCrop).toBeNull();
  });

  test("stores a crop, keeps it through other edits, and resets it", async () => {
    const frame = await framedPhoto("Cropped");
    const res = await crop(frame, { zoom: 2.5, x: -0.4, y: 1 });
    expect(res.status).toBe(200);
    expect(await json(res)).toMatchObject({ photoCrop: { zoom: 2.5, x: -0.4, y: 1 } });

    await api("PATCH", `/frames/${frame.id}`, { name: "Renamed", widthMm: 300, openingWidthMm: 100, openingHeightMm: 100 });
    const kept = (await listFrames()).find((f) => f.id === frame.id)!;
    expect(kept.photoCrop).toEqual({ zoom: 2.5, x: -0.4, y: 1 });

    const reset = await crop(frame, null);
    expect(await json(reset)).toMatchObject({ photoCrop: null });
  });

  test("a new photo, or removing it, clears the crop", async () => {
    const frame = await framedPhoto("Replaced");
    await crop(frame, { zoom: 2, x: 0.5, y: 0 });
    const replaced = await json<FrameJson>(await putPhoto(frame.id, PNG));
    expect(replaced.photoCrop).toBeNull();

    await crop(replaced, { zoom: 2, x: 0.5, y: 0 });
    const removed = await json<FrameJson>(await api("DELETE", `/frames/${frame.id}/photo`));
    expect(removed.photoCrop).toBeNull();
  });

  test("is refused for another photo than the frame's", async () => {
    const frame = await framedPhoto("Stale");
    const replaced = await json<FrameJson>(await putPhoto(frame.id, PNG));
    const stale = await crop(frame, { zoom: 2, x: 0, y: 0 });
    expect(stale.status).toBe(409);
    expect(await json(stale)).toMatchObject({ code: "photo_changed" });
    // The current photo can still be cropped.
    expect((await crop(replaced, { zoom: 2, x: 0, y: 0 })).status).toBe(200);
  });

  test("needs a photo, and the photo it was made for", async () => {
    const bare = await createFrame({ name: "Bare" });
    const none = await api("PATCH", `/frames/${bare.id}`, {
      photoCrop: { zoom: 1, x: 0, y: 0 },
      photoAssignedAt: "2026-01-01T00:00:00.000Z",
    });
    expect(none.status).toBe(409);
    expect(await json(none)).toMatchObject({ code: "photo_missing" });

    const frame = await framedPhoto("Unsaid");
    const unsaid = await api("PATCH", `/frames/${frame.id}`, { photoCrop: { zoom: 1, x: 0, y: 0 } });
    expect(unsaid.status).toBe(400);
  });

  test("rejects an invalid crop", async () => {
    const frame = await framedPhoto("Invalid");
    const invalid = [
      { zoom: 0.5, x: 0, y: 0 },
      { zoom: 21, x: 0, y: 0 },
      { zoom: 2, x: 1.5, y: 0 },
      { zoom: 2, x: 0, y: -1.01 },
      { zoom: 2, x: 0 },
      { zoom: "2", x: 0, y: 0 },
      "centre",
    ];
    for (const photoCrop of invalid) {
      const res = await crop(frame, photoCrop);
      expect(res.status, JSON.stringify(photoCrop)).toBe(400);
    }
    expect((await listFrames()).find((f) => f.id === frame.id)!.photoCrop).toBeNull();
  });
});

describe("black and white", () => {
  test("a set is in colour unless created or changed to black and white", async () => {
    const colour = await createSet("Colour wall");
    expect(colour.blackAndWhite).toBe(false);

    const grey = await json<SetJson>(await api("POST", "/sets", { name: "Grey wall", blackAndWhite: true }));
    expect(grey.blackAndWhite).toBe(true);

    const changed = await api("PATCH", `/sets/${colour.id}`, { blackAndWhite: true });
    expect(await json(changed)).toEqual({ id: colour.id, name: "Colour wall", blackAndWhite: true });
    // Renaming alone keeps it.
    const renamed = await api("PATCH", `/sets/${colour.id}`, { name: "Renamed wall" });
    expect(await json(renamed)).toMatchObject({ name: "Renamed wall", blackAndWhite: true });
    const listed = (await json<SetJson[]>(await api("GET", "/sets"))).find((s) => s.id === colour.id);
    expect(listed?.blackAndWhite).toBe(true);
    // Nothing to change: the set as it is.
    expect(await json(await api("PATCH", `/sets/${colour.id}`, {}))).toMatchObject({ blackAndWhite: true });
  });

  test("a set's blackAndWhite must be true or false", async () => {
    const set = await createSet("Strict");
    for (const blackAndWhite of [null, 1, "yes"]) {
      expect((await api("PATCH", `/sets/${set.id}`, { blackAndWhite })).status, String(blackAndWhite)).toBe(400);
    }
    expect((await api("POST", "/sets", { name: "Bad", blackAndWhite: "no" })).status).toBe(400);
    expect((await api("PATCH", "/sets/999999", { blackAndWhite: true })).status).toBe(404);
  });

  test("a frame follows its set unless it overrides it", async () => {
    const frame = await createFrame({ name: "Follower" });
    expect(frame.blackAndWhite).toBeNull();

    const grey = await createFrame({ name: "Grey", blackAndWhite: true });
    expect(grey.blackAndWhite).toBe(true);

    const colour = await api("PATCH", `/frames/${frame.id}`, { blackAndWhite: false });
    expect(await json(colour)).toMatchObject({ blackAndWhite: false });
    // Other edits keep the override.
    await api("PATCH", `/frames/${frame.id}`, { name: "Still colour" });
    expect((await listFrames()).find((f) => f.id === frame.id)?.blackAndWhite).toBe(false);

    const following = await api("PATCH", `/frames/${frame.id}`, { blackAndWhite: null });
    expect(await json(following)).toMatchObject({ blackAndWhite: null });

    expect((await api("PATCH", `/frames/${frame.id}`, { blackAndWhite: "grey" })).status).toBe(400);
    expect((await api("POST", "/frames", { name: "Bad", widthMm: 100, heightMm: 100, blackAndWhite: 0 })).status).toBe(400);
  });
});

interface HistoryJson {
  id: number;
  frameId: number;
  assignedAt: string;
  removedAt: string;
  photoCrop: { zoom: number; x: number; y: number } | null;
}

describe("photo history", () => {
  const WEBP = new Uint8Array([...new TextEncoder().encode("RIFF"), 0, 0, 0, 0, ...new TextEncoder().encode("WEBPVP8 ")]);

  async function history(query: string): Promise<HistoryJson[]> {
    const res = await api("GET", `/photo-history?${query}`);
    expect(res.status).toBe(200);
    return json<HistoryJson[]>(res);
  }

  function historyPhoto(id: number): Promise<Response> {
    return fetch(`${BASE_URL}/photo-history/${id}/photo`, { headers: { Authorization: `Bearer ${PASSPHRASE}` } });
  }

  async function bytes(res: Response): Promise<Uint8Array> {
    return new Uint8Array(await res.arrayBuffer());
  }

  test("a replaced or removed photo moves into the frame's history, with its crop", async () => {
    const frame = await createFrame({ name: "Historic" });
    expect(await history(`frameId=${frame.id}`)).toEqual([]);

    const first = await json<FrameJson>(await putPhoto(frame.id, JPEG));
    await api("PATCH", `/frames/${frame.id}`, {
      photoCrop: { zoom: 2, x: -0.5, y: 0.25 },
      photoAssignedAt: first.photoAssignedAt,
    });
    const second = await json<FrameJson>(await putPhoto(frame.id, PNG));
    await api("DELETE", `/frames/${frame.id}/photo`);

    const entries = await history(`frameId=${frame.id}`);
    // Most recently removed first.
    expect(entries.map((e) => e.assignedAt)).toEqual([second.photoAssignedAt, first.photoAssignedAt]);
    expect(entries[1]).toMatchObject({ frameId: frame.id, photoCrop: { zoom: 2, x: -0.5, y: 0.25 } });
    expect(entries[0].photoCrop).toBeNull();
    // It was there until the next photo came.
    expect(entries[1].removedAt >= entries[1].assignedAt).toBe(true);
    expect(entries[0].assignedAt >= entries[1].removedAt).toBe(true);

    const old = await historyPhoto(entries[1].id);
    expect(old.status).toBe(200);
    expect(old.headers.get("Content-Type")).toBe("image/jpeg");
    expect(await bytes(old)).toEqual(JPEG);
    expect(await bytes(await historyPhoto(entries[0].id))).toEqual(PNG);
  });

  test("puts a past photo back with its crop; the current one moves into the history", async () => {
    const frame = await createFrame({ name: "Back again" });
    const first = await json<FrameJson>(await putPhoto(frame.id, JPEG));
    await api("PATCH", `/frames/${frame.id}`, { photoCrop: { zoom: 3, x: 1, y: -1 }, photoAssignedAt: first.photoAssignedAt });
    const second = await json<FrameJson>(await putPhoto(frame.id, PNG));
    const [entry] = await history(`frameId=${frame.id}`);

    const res = await api("POST", `/photo-history/${entry.id}/restore`);
    expect(res.status).toBe(200);
    const restored = await json<FrameJson>(res);
    expect(restored.photoCrop).toEqual({ zoom: 3, x: 1, y: -1 });
    // A new photoAssignedAt: clients download it as a new photo.
    expect(restored.photoAssignedAt! > second.photoAssignedAt!).toBe(true);
    expect(await bytes(await getPhoto(frame.id))).toEqual(JPEG);

    // Both past periods are in the history: the first photo's (kept) and
    // the second's (just replaced).
    const entries = await history(`frameId=${frame.id}`);
    expect(entries.map((e) => e.assignedAt)).toEqual([second.photoAssignedAt, first.photoAssignedAt]);

    // Putting back what the frame already shows changes nothing.
    const again = await json<FrameJson>(await api("POST", `/photo-history/${entry.id}/restore`));
    expect(again.photoAssignedAt).toBe(restored.photoAssignedAt);
  });

  test("never reuses a deleted entry's id, so a cached photo can't show another", async () => {
    const frame = await createFrame({ name: "Fresh ids" });
    await putPhoto(frame.id, JPEG);
    await api("DELETE", `/frames/${frame.id}/photo`);
    const [deleted] = await history(`frameId=${frame.id}`);
    expect((await api("DELETE", `/photo-history/${deleted.id}`)).status).toBe(204);

    await putPhoto(frame.id, PNG);
    await api("DELETE", `/frames/${frame.id}/photo`);
    const [entry] = await history(`frameId=${frame.id}`);
    expect(entry.id).toBeGreaterThan(deleted.id);
    expect((await historyPhoto(deleted.id)).status).toBe(404);
  });

  test("puts a photo back into a frame that has none", async () => {
    const frame = await createFrame({ name: "Empty again" });
    await putPhoto(frame.id, WEBP);
    await api("DELETE", `/frames/${frame.id}/photo`);
    const [entry] = await history(`frameId=${frame.id}`);
    const restored = await json<FrameJson>(await api("POST", `/photo-history/${entry.id}/restore`));
    expect(restored.photoAssignedAt).not.toBeNull();
    expect((await getPhoto(frame.id)).headers.get("Content-Type")).toBe("image/webp");
    expect(await history(`frameId=${frame.id}`)).toHaveLength(1);
  });

  test("deletes a past photo; an image the frame or another entry still shows is kept", async () => {
    const frame = await createFrame({ name: "Pruned" });
    await putPhoto(frame.id, JPEG);
    await putPhoto(frame.id, PNG);
    const [jpeg] = await history(`frameId=${frame.id}`);
    // The JPEG back in the frame, then replaced again: two entries, one image.
    await api("POST", `/photo-history/${jpeg.id}/restore`);
    await putPhoto(frame.id, WEBP);
    const entries = await history(`frameId=${frame.id}`);
    expect(entries).toHaveLength(3);
    const again = entries[0];

    expect((await api("DELETE", `/photo-history/${jpeg.id}`)).status).toBe(204);
    expect(await json(await historyPhoto(jpeg.id))).toMatchObject({ code: "history_not_found" });
    expect(await bytes(await historyPhoto(again.id))).toEqual(JPEG);
    expect((await history(`frameId=${frame.id}`)).map((e) => e.id)).not.toContain(jpeg.id);

    expect((await api("DELETE", `/photo-history/${jpeg.id}`)).status).toBe(404);
    expect(await json(await api("POST", `/photo-history/${jpeg.id}/restore`))).toMatchObject({ code: "history_not_found" });
  });

  test("lists a set's history: its frames' past photos", async () => {
    const set = await createSet("History wall");
    const inSet = await createFrame({ name: "On the wall", setId: set.id });
    const elsewhere = await createFrame({ name: "Elsewhere" });
    for (const frame of [inSet, elsewhere]) {
      await putPhoto(frame.id, JPEG);
      await putPhoto(frame.id, PNG);
    }
    const entries = await history(`setId=${set.id}`);
    expect(entries.map((e) => e.frameId)).toEqual([inSet.id]);
    expect(await history(`setId=${(await createSet("Empty wall")).id}`)).toEqual([]);
  });

  test("checks what it's asked for", async () => {
    expect((await api("GET", "/photo-history")).status).toBe(400);
    expect((await api("GET", "/photo-history?frameId=1&setId=1")).status).toBe(400);
    expect(await json(await api("GET", "/photo-history?frameId=999999"))).toMatchObject({ code: "frame_not_found" });
    expect(await json(await api("GET", "/photo-history?setId=999999"))).toMatchObject({ code: "set_not_found" });
    expect(await json(await api("GET", "/photo-history?frameId=abc"))).toMatchObject({ code: "frame_not_found" });
    expect((await historyPhoto(999999)).status).toBe(404);
    expect((await api("POST", "/photo-history/999999/restore")).status).toBe(404);
    expect((await api("DELETE", "/photo-history/abc")).status).toBe(404);
  });

  test("deleting a frame deletes its history", async () => {
    const frame = await createFrame({ name: "Forgotten" });
    await putPhoto(frame.id, JPEG);
    await putPhoto(frame.id, PNG);
    const [entry] = await history(`frameId=${frame.id}`);
    expect((await api("DELETE", `/frames/${frame.id}`)).status).toBe(204);
    expect(await json(await historyPhoto(entry.id))).toMatchObject({ code: "history_not_found" });
  });
});
