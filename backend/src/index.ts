import { Hono, type Context } from "hono";
import { cors } from "hono/cors";
import { requirePassphrase } from "./auth";
import type {
  Bindings, Frame, FrameRow, FrameSet, PhotoCrop, PhotoHistoryEntry, PhotoHistoryRow, SetRow, Unit,
} from "./types";

const MAX_NAME_LENGTH = 100;
// Largest frame side, and furthest a frame can sit from its set's top-left
// corner: generous bounds that still catch typos (e.g. cm typed as mm).
const MAX_SIZE_MM = 3000;
const MAX_POSITION_MM = 20000;
// Gap left between a frame and its neighbour when it's added to a set
// without a position (placed to the right of the set's other frames).
const AUTO_PLACE_GAP_MM = 50;

// Most a photo can be zoomed into when cropping it to its opening.
const MAX_CROP_ZOOM = 20;

// Largest photo accepted: a full-resolution phone photo is well under this.
const MAX_PHOTO_BYTES = 25 * 1024 * 1024;

const FRAME_COLUMNS =
  "id, name, width_mm, height_mm, unit, set_id, x_mm, y_mm, opening_width_mm, opening_height_mm, photo_key, photo_content_type, photo_assigned_at, " +
  "photo_crop_zoom, photo_crop_x, photo_crop_y, black_and_white";

const SET_COLUMNS = "id, name, black_and_white";

const HISTORY_COLUMNS =
  "id, frame_id, photo_key, photo_content_type, assigned_at, removed_at, crop_zoom, crop_x, crop_y";

/** Now, as photo_assigned_at and the history's timestamps are written. */
const NOW = "strftime('%Y-%m-%dT%H:%M:%fZ', 'now')";

const app = new Hono<{ Bindings: Bindings }>();

// The Flutter web app is served from a different origin (GitHub Pages)
// than this Worker, so every request is cross-origin. `origin: "*"` is
// safe since auth is a passphrase in an Authorization header, not a
// cookie - there's no session for a wildcard origin to leak.
app.use(
  "*",
  cors({
    origin: "*",
    allowHeaders: ["Content-Type", "Authorization"],
    allowMethods: ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    // Lets the web app read which photo GET /frames/:id/photo sent.
    exposeHeaders: ["X-Photo-Assigned-At"],
  }),
);
app.use("*", requirePassphrase);

// `app` lets clients tell an Imprimur backend apart from the other apps'
// backends (Frawly, Hisso...) that answer /health the same way.
app.get("/health", (c) => c.json({ ok: true, app: "imprimur" }));

// --- Validation helpers -----------------------------------------------------

/**
 * A 400 answer. Errors are `{ error, code? }`: `error` is English text for
 * people and the MCP server; `code`, on the errors a user can hit, is a
 * stable name the app shows in the user's language.
 */
class BadRequest extends Error {
  constructor(
    message: string,
    readonly code?: string,
  ) {
    super(message);
  }
}

async function readBody(c: {
  req: { json: () => Promise<unknown> };
}): Promise<Record<string, unknown>> {
  const body = await c.req.json().catch(() => null);
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    throw new BadRequest("Body must be a JSON object.");
  }
  return body as Record<string, unknown>;
}

function parseName(value: unknown): string {
  const name = typeof value === "string" ? value.trim() : "";
  if (!name) throw new BadRequest("Name must not be empty.");
  if (name.length > MAX_NAME_LENGTH) {
    throw new BadRequest(`Name must be at most ${MAX_NAME_LENGTH} characters.`, "name_too_long");
  }
  return name;
}

function parseSize(value: unknown, field: string): number {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new BadRequest(`${field} must be a number of millimetres.`);
  }
  if (value <= 0 || value > MAX_SIZE_MM) {
    throw new BadRequest(`${field} must be between 0 and ${MAX_SIZE_MM} mm.`);
  }
  return value;
}

function parsePosition(value: unknown, field: string): number {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new BadRequest(`${field} must be a number of millimetres.`);
  }
  if (value < 0 || value > MAX_POSITION_MM) {
    throw new BadRequest(`${field} must be between 0 and ${MAX_POSITION_MM} mm.`);
  }
  return value;
}

/** How far over the frame's size an opening may be typed and still count
 * as the whole frame (see parseOpening). Same as the app's dialog. */
const OPENING_TOLERANCE_MM = 0.2;

type Opening = { widthMm: number; heightMm: number } | null;

/** The photo opening in [body] (openingWidthMm/openingHeightMm, given
 * together: numbers, or both null to clear it), else [current]. It must fit
 * inside the frame's outer size. */
function parseOpening(
  body: Record<string, unknown>,
  current: Opening,
  outer: { widthMm: number; heightMm: number },
): Opening {
  let opening = current;
  const width = body.openingWidthMm;
  const height = body.openingHeightMm;
  if (width !== undefined || height !== undefined) {
    if (width === null && height === null) {
      opening = null;
    } else if (width === undefined || height === undefined || width === null || height === null) {
      throw new BadRequest("openingWidthMm and openingHeightMm go together: both numbers, or both null.");
    } else {
      opening = {
        widthMm: parseSize(width, "openingWidthMm"),
        heightMm: parseSize(height, "openingHeightMm"),
      };
    }
  }
  if (!opening) return null;
  // A hair over is the whole frame, stored as exactly its size: lengths are
  // shown rounded to 2 decimals, up to 0.005 in (0.127 mm) off, so an
  // opening typed as the size shown can be that much larger.
  const tolerance = OPENING_TOLERANCE_MM;
  if (opening.widthMm > outer.widthMm + tolerance || opening.heightMm > outer.heightMm + tolerance) {
    throw new BadRequest("The photo opening must fit inside the frame.", "opening_too_large");
  }
  return {
    widthMm: Math.min(opening.widthMm, outer.widthMm),
    heightMm: Math.min(opening.heightMm, outer.heightMm),
  };
}

/** A photo crop ({ zoom, x, y }, see PhotoCrop), or null for the default. */
function parseCrop(value: unknown): PhotoCrop | null {
  if (value === null) return null;
  const crop = value as Record<string, unknown> | undefined;
  const number = (v: unknown) => typeof v === "number" && Number.isFinite(v);
  if (
    typeof crop !== "object" || crop === null ||
    !number(crop.zoom) || !number(crop.x) || !number(crop.y)
  ) {
    throw new BadRequest("photoCrop must be { zoom, x, y } (numbers) or null.");
  }
  const { zoom, x, y } = crop as { zoom: number; x: number; y: number };
  if (zoom < 1 || zoom > MAX_CROP_ZOOM) {
    throw new BadRequest(`photoCrop.zoom must be between 1 and ${MAX_CROP_ZOOM}.`);
  }
  if (Math.abs(x) > 1 || Math.abs(y) > 1) {
    throw new BadRequest("photoCrop.x and photoCrop.y must be between -1 and 1.");
  }
  return { zoom, x, y };
}

function parseUnit(value: unknown): Unit {
  if (value === "in" || value === "cm") return value;
  throw new BadRequest('unit must be "in" or "cm".');
}

function parseId(raw: string | undefined): number | null {
  if (!raw || !/^\d+$/.test(raw)) return null;
  const id = Number(raw);
  return Number.isSafeInteger(id) && id > 0 ? id : null;
}

/** null (no set) or the id of a set that exists. */
async function parseSetId(db: D1Database, value: unknown): Promise<number | null> {
  if (value === null) return null;
  if (typeof value !== "number" || !Number.isSafeInteger(value) || value <= 0) {
    throw new BadRequest("setId must be a set id or null.");
  }
  const exists = await db
    .prepare("select 1 as found from sets where id = ?")
    .bind(value)
    .first();
  if (!exists) throw new BadRequest(`Set ${value} does not exist.`, "set_not_found");
  return value;
}

app.onError((error, c) => {
  if (error instanceof BadRequest) {
    return c.json(
      error.code ? { error: error.message, code: error.code } : { error: error.message },
      400,
    );
  }
  console.error(error);
  return c.json({ error: "Internal error." }, 500);
});

function toFrame(row: FrameRow): Frame {
  return {
    id: row.id,
    name: row.name,
    widthMm: row.width_mm,
    heightMm: row.height_mm,
    unit: row.unit,
    setId: row.set_id,
    xMm: row.x_mm,
    yMm: row.y_mm,
    openingWidthMm: row.opening_width_mm,
    openingHeightMm: row.opening_height_mm,
    photoAssignedAt: row.photo_assigned_at,
    photoCrop:
      row.photo_crop_zoom !== null && row.photo_crop_x !== null && row.photo_crop_y !== null
        ? { zoom: row.photo_crop_zoom, x: row.photo_crop_x, y: row.photo_crop_y }
        : null,
    blackAndWhite: row.black_and_white === null ? null : row.black_and_white === 1,
  };
}

function toHistoryEntry(row: PhotoHistoryRow): PhotoHistoryEntry {
  return {
    id: row.id,
    frameId: row.frame_id,
    assignedAt: row.assigned_at,
    removedAt: row.removed_at,
    photoCrop:
      row.crop_zoom !== null && row.crop_x !== null && row.crop_y !== null
        ? { zoom: row.crop_zoom, x: row.crop_x, y: row.crop_y }
        : null,
  };
}

function toSet(row: SetRow): FrameSet {
  return { id: row.id, name: row.name, blackAndWhite: row.black_and_white === 1 };
}

/** A set's blackAndWhite: true or false. */
function parseSetBlackAndWhite(value: unknown): 0 | 1 {
  if (typeof value !== "boolean") throw new BadRequest("blackAndWhite must be true or false.");
  return value ? 1 : 0;
}

/** A frame's blackAndWhite: true or false, or null to follow its set. */
function parseFrameBlackAndWhite(value: unknown): 0 | 1 | null {
  if (value === null) return null;
  if (typeof value !== "boolean") throw new BadRequest("blackAndWhite must be true, false or null.");
  return value ? 1 : 0;
}

/** The image type of [bytes], read from its first bytes rather than
 * trusting the client's Content-Type: one of the formats the app can show
 * everywhere (JPEG, PNG, WebP), "heif" for HEIC/HEIF (recognised only to
 * reject it with a clear message), or null for anything else. */
function sniffImageType(bytes: Uint8Array): string | null {
  const ascii = (start: number, end: number) =>
    String.fromCharCode(...bytes.subarray(start, end));
  if (bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff) {
    return "image/jpeg";
  }
  if (ascii(0, 8) === "\x89PNG\r\n\x1a\n") return "image/png";
  if (ascii(0, 4) === "RIFF" && ascii(8, 12) === "WEBP") return "image/webp";
  if (ascii(4, 8) === "ftyp") {
    // An ISO media file: its major brand (bytes 8-12) and compatible
    // brands (from byte 16 to the end of the ftyp box) say what it is.
    // HEIC files list an HEVC brand; the generic "mif1"/"msf1" brands are
    // shared with AVIF, so they alone don't make a file HEIC.
    const boxSize = (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    const end = Math.min(boxSize, bytes.length, 256);
    const brands = [ascii(8, 12)];
    for (let i = 16; i + 4 <= end; i += 4) brands.push(ascii(i, i + 4));
    const hevcBrands = ["heic", "heix", "heim", "heis", "hevc", "hevx"];
    if (brands.some((b) => hevcBrands.includes(b))) return "heif";
  }
  return null;
}

/** Deletes a photo's R2 object without making the request wait for it or
 * fail because of it: by the time this runs, no frame row points at the
 * object any more, so a failed delete only leaves an unused object behind
 * (logged) - the request itself has succeeded. */
function deletePhotoLater(
  c: Context<{ Bindings: Bindings }>,
  key: string,
): void {
  c.executionCtx.waitUntil(
    c.env.PHOTOS.delete(key).catch((error: unknown) => {
      console.error(`Could not delete photo object ${key}:`, error);
    }),
  );
}

/** The statement that moves frame [id]'s current photo, if it's still
 * [key], into its history (with its crop, removed now) - batched with the
 * one that replaces or removes it, under the same condition, so both apply
 * or neither. With [entryId], only while that history entry still exists
 * (see POST /photo-history/:id/restore). */
function archivePhoto(
  db: D1Database,
  id: number,
  key: string | null,
  entryId?: number,
): D1PreparedStatement {
  const entryGuard = entryId === undefined ? "" : " and exists (select 1 from photo_history where id = ?)";
  return db
    .prepare(
      `insert into photo_history (frame_id, photo_key, photo_content_type, assigned_at, removed_at,
         crop_zoom, crop_x, crop_y)
       select id, photo_key, coalesce(photo_content_type, 'application/octet-stream'),
         photo_assigned_at, ${NOW}, photo_crop_zoom, photo_crop_x, photo_crop_y
       from frames where id = ? and photo_key = ?${entryGuard}`,
    )
    .bind(...(entryId === undefined ? [id, key] : [id, key, entryId]));
}

async function findFrame(db: D1Database, id: number): Promise<FrameRow | null> {
  return db
    .prepare(`select ${FRAME_COLUMNS} from frames where id = ?`)
    .bind(id)
    .first<FrameRow>();
}

/** Where to put a frame added to [setId] without a position: to the right
 * of the set's other frames (or the top-left corner of an empty set). */
async function autoPlace(
  db: D1Database,
  setId: number,
  excludeFrameId: number | null,
): Promise<{ xMm: number; yMm: number }> {
  const row = await db
    .prepare(
      "select max(x_mm + width_mm) as right_edge from frames where set_id = ? and id is not ?",
    )
    .bind(setId, excludeFrameId)
    .first<{ right_edge: number | null }>();
  const rightEdge = row?.right_edge;
  return {
    xMm: rightEdge == null ? 0 : rightEdge + AUTO_PLACE_GAP_MM,
    yMm: 0,
  };
}

// --- Sets -------------------------------------------------------------------

app.get("/sets", async (c) => {
  const { results } = await c.env.DB.prepare(
    `select ${SET_COLUMNS} from sets order by name collate nocase asc, id asc`,
  ).all<SetRow>();
  return c.json(results.map(toSet));
});

// A new set: name, and optionally blackAndWhite (false by default).
app.post("/sets", async (c) => {
  const body = await readBody(c);
  const name = parseName(body.name);
  const blackAndWhite =
    body.blackAndWhite === undefined ? 0 : parseSetBlackAndWhite(body.blackAndWhite);
  const row = await c.env.DB.prepare(
    `insert into sets (name, black_and_white) values (?, ?) returning ${SET_COLUMNS}`,
  )
    .bind(name, blackAndWhite)
    .first<SetRow>();
  return c.json(toSet(row!), 201);
});

// Partial update: name and/or blackAndWhite.
app.patch("/sets/:id", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Set not found.", code: "set_not_found" }, 404);
  const body = await readBody(c);
  const columns: string[] = [];
  const values: unknown[] = [];
  if (body.name !== undefined) {
    columns.push("name = ?");
    values.push(parseName(body.name));
  }
  if (body.blackAndWhite !== undefined) {
    columns.push("black_and_white = ?");
    values.push(parseSetBlackAndWhite(body.blackAndWhite));
  }
  const row = columns.length
    ? await c.env.DB.prepare(`update sets set ${columns.join(", ")} where id = ? returning ${SET_COLUMNS}`)
        .bind(...values, id)
        .first<SetRow>()
    : await c.env.DB.prepare(`select ${SET_COLUMNS} from sets where id = ?`).bind(id).first<SetRow>();
  if (!row) return c.json({ error: "Set not found.", code: "set_not_found" }, 404);
  return c.json(toSet(row));
});

// Deleting a set keeps its frames: they become unassigned (no set, no
// position). Both statements run in one batch so a set is never deleted
// while its frames still point at it.
app.delete("/sets/:id", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Set not found.", code: "set_not_found" }, 404);
  const [, deleted] = await c.env.DB.batch([
    c.env.DB.prepare(
      "update frames set set_id = null, x_mm = null, y_mm = null where set_id = ?",
    ).bind(id),
    c.env.DB.prepare("delete from sets where id = ?").bind(id),
  ]);
  if (!deleted.meta.changes) return c.json({ error: "Set not found.", code: "set_not_found" }, 404);
  return c.body(null, 204);
});

// --- Frames -----------------------------------------------------------------

app.get("/frames", async (c) => {
  const { results } = await c.env.DB.prepare(
    `select ${FRAME_COLUMNS} from frames order by name collate nocase asc, id asc`,
  ).all<FrameRow>();
  return c.json(results.map(toFrame));
});

app.post("/frames", async (c) => {
  const db = c.env.DB;
  const body = await readBody(c);
  const name = parseName(body.name);
  const widthMm = parseSize(body.widthMm, "widthMm");
  const heightMm = parseSize(body.heightMm, "heightMm");
  const unit = body.unit === undefined ? "in" : parseUnit(body.unit);
  const opening = parseOpening(body, null, { widthMm, heightMm });
  const setId = body.setId === undefined ? null : await parseSetId(db, body.setId);

  if (setId === null && (body.xMm !== undefined || body.yMm !== undefined)) {
    throw new BadRequest("xMm/yMm need a setId: only frames in a set have a position.");
  }
  let xMm: number | null = null;
  let yMm: number | null = null;
  if (setId !== null) {
    if (body.xMm !== undefined || body.yMm !== undefined) {
      // A missing coordinate is 0, like PATCH keeps the current one.
      xMm = body.xMm === undefined ? 0 : parsePosition(body.xMm, "xMm");
      yMm = body.yMm === undefined ? 0 : parsePosition(body.yMm, "yMm");
    } else {
      ({ xMm, yMm } = await autoPlace(db, setId, null));
    }
  }

  const blackAndWhite =
    body.blackAndWhite === undefined ? null : parseFrameBlackAndWhite(body.blackAndWhite);

  const row = await db
    .prepare(
      `insert into frames (name, width_mm, height_mm, unit, set_id, x_mm, y_mm,
         opening_width_mm, opening_height_mm, black_and_white)
       values (?, ?, ?, ?, ?, ?, ?, ?, ?, ?) returning ${FRAME_COLUMNS}`,
    )
    .bind(
      name, widthMm, heightMm, unit, setId, xMm, yMm,
      opening?.widthMm ?? null, opening?.heightMm ?? null, blackAndWhite,
    )
    .first<FrameRow>();
  return c.json(toFrame(row!), 201);
});

// Partial update: any of name, widthMm, heightMm, unit, setId, xMm, yMm,
// blackAndWhite (null: as its set), and the opening (openingWidthMm +
// openingHeightMm together). A smaller
// outer size must still hold the opening.
// The photo's crop (photoCrop, or null for the default) is for one photo:
// it comes with that photo's photoAssignedAt, and is refused
// (409 photo_changed) if the frame has another photo by then.
// Moving a frame to another set without giving a position places it to the
// right of that set's frames; unassigning it (setId: null) clears its
// position.
app.patch("/frames/:id", async (c) => {
  const db = c.env.DB;
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const current = await findFrame(db, id);
  if (!current) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const body = await readBody(c);

  const name = body.name === undefined ? current.name : parseName(body.name);
  const widthMm =
    body.widthMm === undefined ? current.width_mm : parseSize(body.widthMm, "widthMm");
  const heightMm =
    body.heightMm === undefined ? current.height_mm : parseSize(body.heightMm, "heightMm");
  const unit = body.unit === undefined ? current.unit : parseUnit(body.unit);
  const currentOpening =
    current.opening_width_mm !== null && current.opening_height_mm !== null
      ? { widthMm: current.opening_width_mm, heightMm: current.opening_height_mm }
      : null;
  const opening = parseOpening(body, currentOpening, { widthMm, heightMm });
  const setId =
    body.setId === undefined ? current.set_id : await parseSetId(db, body.setId);

  let xMm: number | null = null;
  let yMm: number | null = null;
  if (setId !== null) {
    const positionGiven = body.xMm !== undefined || body.yMm !== undefined;
    if (positionGiven) {
      xMm = body.xMm === undefined ? current.x_mm ?? 0 : parsePosition(body.xMm, "xMm");
      yMm = body.yMm === undefined ? current.y_mm ?? 0 : parsePosition(body.yMm, "yMm");
    } else if (setId === current.set_id && current.x_mm !== null && current.y_mm !== null) {
      xMm = current.x_mm;
      yMm = current.y_mm;
    } else {
      ({ xMm, yMm } = await autoPlace(db, setId, id));
    }
  }

  // Write only what the request gives, so a move or rename never puts back
  // a size another edit changed meanwhile.
  const columns: string[] = [];
  const values: unknown[] = [];
  const write = (column: string, value: unknown) => {
    columns.push(`${column} = ?`);
    values.push(value);
  };
  if (body.name !== undefined) write("name", name);
  if (body.unit !== undefined) write("unit", unit);
  if (body.blackAndWhite !== undefined) {
    write("black_and_white", parseFrameBlackAndWhite(body.blackAndWhite));
  }
  if (body.setId !== undefined || body.xMm !== undefined || body.yMm !== undefined) {
    write("set_id", setId);
    write("x_mm", xMm);
    write("y_mm", yMm);
  }
  const sizeGiven =
    body.widthMm !== undefined || body.heightMm !== undefined ||
    body.openingWidthMm !== undefined || body.openingHeightMm !== undefined;
  const guards: string[] = [];
  const guardValues: unknown[] = [];
  const cropGiven = body.photoCrop !== undefined;
  if (cropGiven) {
    const crop = parseCrop(body.photoCrop);
    const photo = body.photoAssignedAt;
    if (typeof photo !== "string") {
      throw new BadRequest("photoCrop needs the photoAssignedAt of the photo it crops.");
    }
    if (current.photo_assigned_at === null) {
      return c.json({ error: "This frame has no photo.", code: "photo_missing" }, 409);
    }
    if (photo !== current.photo_assigned_at) return photoChanged(c);
    write("photo_crop_zoom", crop?.zoom ?? null);
    write("photo_crop_x", crop?.x ?? null);
    write("photo_crop_y", crop?.y ?? null);
    guards.push("photo_assigned_at = ?");
    guardValues.push(photo);
  }
  if (sizeGiven) {
    write("width_mm", widthMm);
    write("height_mm", heightMm);
    write("opening_width_mm", opening?.widthMm ?? null);
    write("opening_height_mm", opening?.heightMm ?? null);
    // Only if the size and opening checked above are still the frame's:
    // another edit meanwhile could make them not fit.
    guards.push("width_mm = ?", "height_mm = ?", "opening_width_mm is ?", "opening_height_mm is ?");
    guardValues.push(current.width_mm, current.height_mm, current.opening_width_mm, current.opening_height_mm);
  }
  if (columns.length === 0) return c.json(toFrame(current));

  const guard = guards.map((g) => ` and ${g}`).join("");
  const row = await db
    .prepare(`update frames set ${columns.join(", ")} where id = ?${guard} returning ${FRAME_COLUMNS}`)
    .bind(...values, id, ...guardValues)
    .first<FrameRow>();
  if (!row) {
    const now = guards.length > 0 ? await findFrame(db, id) : null;
    if (!now) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
    return cropGiven && now.photo_assigned_at !== current.photo_assigned_at
      ? photoChanged(c)
      : c.json({ error: "The frame changed meanwhile. Try again.", code: "frame_changed" }, 409);
  }
  return c.json(toFrame(row));
});

// Deleting a frame deletes its photo and its photo history too, images
// included. One batch, so the history's images are deleted only along with
// the frame. (A frame's images are only ever its own: a photo is put back
// only into the frame it came from.)
app.delete("/frames/:id", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const db = c.env.DB;
  const [history, frame] = await db.batch<{ photo_key: string | null }>([
    db.prepare("delete from photo_history where frame_id = ? returning photo_key").bind(id),
    db.prepare("delete from frames where id = ? returning photo_key").bind(id),
  ]);
  if (!frame.results.length) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const keys = new Set([...history.results, ...frame.results].map((r) => r.photo_key));
  for (const key of keys) if (key) deletePhotoLater(c, key);
  return c.body(null, 204);
});

// --- Photos -----------------------------------------------------------------

// Assigns a photo to a frame, replacing the one it had (which moves into
// its history). The body is the image file itself (JPEG, PNG or WebP), not
// JSON, and must state its size (Content-Length) so an oversized upload is
// refused before it's read. Returns the updated frame.
app.put("/frames/:id/photo", async (c) => {
  const db = c.env.DB;
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const lengthHeader = c.req.header("Content-Length");
  if (lengthHeader === undefined || !/^\d+$/.test(lengthHeader)) {
    return c.json({ error: "The upload must state its size (Content-Length)." }, 411);
  }
  if (Number(lengthHeader) > MAX_PHOTO_BYTES) return photoTooLarge(c);
  const current = await findFrame(db, id);
  if (!current) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);

  const bytes = new Uint8Array(await c.req.arrayBuffer());
  if (bytes.length > MAX_PHOTO_BYTES) return photoTooLarge(c);
  if (bytes.length === 0) throw new BadRequest("The photo is empty.", "photo_empty");
  const contentType = sniffImageType(bytes);
  if (contentType === "heif") {
    // Browsers other than Safari, and older Android, can't show HEIC.
    throw new BadRequest(
      "HEIC photos aren't supported yet. Choose a JPEG, or set your camera to save JPEG.",
      "photo_heic",
    );
  }
  if (!contentType) {
    throw new BadRequest("The photo must be a JPEG, PNG or WebP image.", "photo_unsupported");
  }

  const key = `frames/${id}/${crypto.randomUUID()}`;
  await c.env.PHOTOS.put(key, bytes, { httpMetadata: { contentType } });
  // Only replaces the photo this request saw, so the photo moved into the
  // history is never one another request just assigned.
  let row: FrameRow | null;
  try {
    const [, updated] = await db.batch<FrameRow>([
      archivePhoto(db, id, current.photo_key),
      db
        .prepare(
          `update frames set photo_key = ?, photo_content_type = ?,
             photo_assigned_at = ${NOW},
             photo_crop_zoom = null, photo_crop_x = null, photo_crop_y = null
           where id = ? and photo_key is ?
           returning ${FRAME_COLUMNS}`,
        )
        .bind(key, contentType, id, current.photo_key),
    ]);
    row = updated.results[0] ?? null;
  } catch (error) {
    // Nothing points at the new object: don't leave it behind.
    deletePhotoLater(c, key);
    throw error;
  }
  if (!row) {
    // The frame was deleted, or given another photo, while this one
    // uploaded.
    deletePhotoLater(c, key);
    return (await findFrame(db, id))
      ? photoChanged(c)
      : c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  }
  return c.json(toFrame(row));
});

function photoChanged(c: { json: (body: unknown, status: 409) => Response }) {
  return c.json({ error: "The frame's photo changed meanwhile. Try again.", code: "photo_changed" }, 409);
}

function photoTooLarge(c: { json: (body: unknown, status: 413) => Response }) {
  return c.json(
    {
      error: `The photo must be at most ${MAX_PHOTO_BYTES / 1024 / 1024} MB.`,
      code: "photo_too_large",
    },
    413,
  );
}

// The frame's current photo, as the image file it was uploaded as.
app.get("/frames/:id/photo", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  // If the photo is replaced between reading its key and fetching it, the
  // old object may already be deleted: look the frame up again and fetch
  // its new photo rather than answer that it has none.
  let frame: FrameRow | null = null;
  let object: R2ObjectBody | null = null;
  for (let attempt = 0; attempt < 2 && !object; attempt++) {
    frame = await findFrame(c.env.DB, id);
    if (!frame) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
    if (!frame.photo_key) return c.json({ error: "This frame has no photo.", code: "photo_missing" }, 404);
    object = await c.env.PHOTOS.get(frame.photo_key);
  }
  if (!frame || !object) return c.json({ error: "This frame's photo is missing.", code: "photo_missing" }, 404);
  return c.body(object.body, 200, {
    "Content-Type": frame.photo_content_type ?? "application/octet-stream",
    "Content-Length": String(object.size),
    // The URL stays the same when the photo changes: clients check
    // photoAssignedAt rather than caching this response.
    "Cache-Control": "private, no-store",
    // Which photo this is: the frame's photoAssignedAt, so a client whose
    // frame list is out of date knows it got a newer photo.
    "X-Photo-Assigned-At": frame.photo_assigned_at ?? "",
  });
});

// Takes the photo out of a frame, into its history. Returns the updated
// frame.
app.delete("/frames/:id/photo", async (c) => {
  const id = parseId(c.req.param("id"));
  if (id === null) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  const db = c.env.DB;
  const current = await findFrame(db, id);
  if (!current) return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  if (!current.photo_key) return c.json(toFrame(current));
  const [, updated] = await db.batch<FrameRow>([
    archivePhoto(db, id, current.photo_key),
    db
      .prepare(
        `update frames set photo_key = null, photo_content_type = null,
           photo_assigned_at = null,
           photo_crop_zoom = null, photo_crop_x = null, photo_crop_y = null
         where id = ? and photo_key = ?
         returning ${FRAME_COLUMNS}`,
      )
      .bind(id, current.photo_key),
  ]);
  const row = updated.results[0];
  if (!row) {
    return (await findFrame(db, id))
      ? photoChanged(c)
      : c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
  }
  return c.json(toFrame(row));
});

// --- Photo history ----------------------------------------------------------

function historyNotFound(c: { json: (body: unknown, status: 404) => Response }) {
  return c.json({ error: "This photo is no longer in the history.", code: "history_not_found" }, 404);
}

async function findHistoryEntry(db: D1Database, id: number): Promise<PhotoHistoryRow | null> {
  return db
    .prepare(`select ${HISTORY_COLUMNS} from photo_history where id = ?`)
    .bind(id)
    .first<PhotoHistoryRow>();
}

// The photos a frame held before its current one (?frameId=), or every
// frame of a set did (?setId=: the frames in it now) - most recently
// removed first. A frame's current photo isn't in it: it's the frame's
// photoAssignedAt.
app.get("/photo-history", async (c) => {
  const db = c.env.DB;
  const frameParam = c.req.query("frameId");
  const setParam = c.req.query("setId");
  if ((frameParam === undefined) === (setParam === undefined)) {
    throw new BadRequest("Give either frameId or setId.");
  }
  let query: D1PreparedStatement;
  if (frameParam !== undefined) {
    const frameId = parseId(frameParam);
    if (frameId === null || !(await findFrame(db, frameId))) {
      return c.json({ error: "Frame not found.", code: "frame_not_found" }, 404);
    }
    query = db
      .prepare(`select ${HISTORY_COLUMNS} from photo_history where frame_id = ? order by removed_at desc, id desc`)
      .bind(frameId);
  } else {
    const setId = parseId(setParam);
    const set = setId === null ? null : await db.prepare("select 1 as found from sets where id = ?").bind(setId).first();
    if (!set) return c.json({ error: "Set not found.", code: "set_not_found" }, 404);
    const columns = HISTORY_COLUMNS.split(", ").map((column) => `h.${column}`).join(", ");
    query = db
      .prepare(
        `select ${columns} from photo_history h join frames f on f.id = h.frame_id
         where f.set_id = ? order by h.removed_at desc, h.id desc`,
      )
      .bind(setId);
  }
  const { results } = await query.all<PhotoHistoryRow>();
  return c.json(results.map(toHistoryEntry));
});

// A past photo, as the image file it was uploaded as. It never changes.
app.get("/photo-history/:id/photo", async (c) => {
  const id = parseId(c.req.param("id"));
  const entry = id === null ? null : await findHistoryEntry(c.env.DB, id);
  if (!entry) return historyNotFound(c);
  const object = await c.env.PHOTOS.get(entry.photo_key);
  if (!object) return c.json({ error: "This photo is missing.", code: "photo_missing" }, 404);
  return c.body(object.body, 200, {
    "Content-Type": entry.photo_content_type,
    "Content-Length": String(object.size),
    "Cache-Control": "private, max-age=31536000, immutable",
  });
});

// Puts a past photo back in its frame, with the crop it had: it becomes
// the frame's photo again (a new photoAssignedAt), and the frame's current
// photo, if any, moves into the history - nothing is lost. The entry stays,
// recording when the photo was there before. Returns the updated frame.
app.post("/photo-history/:id/restore", async (c) => {
  const db = c.env.DB;
  const id = parseId(c.req.param("id"));
  const entry = id === null ? null : await findHistoryEntry(db, id);
  if (!entry) return historyNotFound(c);
  const frame = await findFrame(db, entry.frame_id);
  if (!frame) return historyNotFound(c);
  // Already the frame's photo (put back before): nothing to do.
  if (frame.photo_key === entry.photo_key) return c.json(toFrame(frame));
  // Only over the photo this request saw, and only while the entry (and so
  // its image) still exists: see DELETE /photo-history/:id.
  const [, updated] = await db.batch<FrameRow>([
    archivePhoto(db, frame.id, frame.photo_key, entry.id),
    db
      .prepare(
        `update frames set photo_key = ?, photo_content_type = ?,
           photo_assigned_at = ${NOW},
           photo_crop_zoom = ?, photo_crop_x = ?, photo_crop_y = ?
         where id = ? and photo_key is ? and exists (select 1 from photo_history where id = ?)
         returning ${FRAME_COLUMNS}`,
      )
      .bind(
        entry.photo_key, entry.photo_content_type,
        entry.crop_zoom, entry.crop_x, entry.crop_y,
        frame.id, frame.photo_key, entry.id,
      ),
  ]);
  const row = updated.results[0];
  if (!row) return (await findHistoryEntry(db, entry.id)) ? photoChanged(c) : historyNotFound(c);
  return c.json(toFrame(row));
});

// Deletes a past photo from the history for good: its image too, unless
// the frame shows it again or another entry is the same photo (put back
// and replaced again).
app.delete("/photo-history/:id", async (c) => {
  const db = c.env.DB;
  const id = parseId(c.req.param("id"));
  if (id === null) return historyNotFound(c);
  const deleted = await db
    .prepare("delete from photo_history where id = ? returning photo_key")
    .bind(id)
    .first<{ photo_key: string }>();
  if (!deleted) return historyNotFound(c);
  const stillUsed = await db
    .prepare(
      `select 1 as used from frames where photo_key = ?1
       union all select 1 from photo_history where photo_key = ?1 limit 1`,
    )
    .bind(deleted.photo_key)
    .first();
  if (!stillUsed) deletePhotoLater(c, deleted.photo_key);
  return c.body(null, 204);
});

export default app;
