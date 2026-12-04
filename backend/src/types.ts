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
  opening_width_mm: number | null;
  opening_height_mm: number | null;
  photo_key: string | null;
  photo_content_type: string | null;
  photo_assigned_at: string | null;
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
  /** The photo opening - the window the photo shows through, inside the
   * mat if there is one, centred in the frame - or both null when it's not
   * known yet. At most the frame's outer size. */
  openingWidthMm: number | null;
  openingHeightMm: number | null;
  /** When the frame's current photo was assigned (ISO 8601, UTC), or null
   * when it has none. Changes with every new photo, so clients can use it
   * to tell whether a photo they already downloaded is still current. The
   * image itself is at GET /frames/:id/photo. */
  photoAssignedAt: string | null;
}

/** A set of frames hung together on one wall. */
export interface FrameSet {
  id: number;
  name: string;
}

export interface Bindings {
  DB: D1Database;
  // The frames' photos (see migrations/0003_frame_photos.sql).
  PHOTOS: R2Bucket;
  // Shared secret checked on every request - see src/auth.ts. This app has
  // no multi-user auth, just a single owner keeping strangers out (see
  // CLAUDE.md's "Auth model").
  API_PASSPHRASE: string;
}
