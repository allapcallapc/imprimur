export type Unit = "in" | "cm";

/** A frame as stored in D1 (snake_case columns). */
export interface FrameRow {
  id: number;
  name: string;
  width_mm: number;
  height_mm: number;
  unit: Unit;
  set_id: number | null;
  x_mm: number | null;
  y_mm: number | null;
}

/** A frame as returned by the API. Sizes/positions are always millimetres. */
export interface Frame {
  id: number;
  name: string;
  widthMm: number;
  heightMm: number;
  unit: Unit;
  setId: number | null;
  xMm: number | null;
  yMm: number | null;
}

/** A set of frames hung together on one wall. */
export interface FrameSet {
  id: number;
  name: string;
}

export interface Bindings {
  DB: D1Database;
  // Shared secret checked on every request - see src/auth.ts. This app has
  // no multi-user auth, just a single owner keeping strangers out (see
  // CLAUDE.md's "Auth model").
  API_PASSPHRASE: string;
}
