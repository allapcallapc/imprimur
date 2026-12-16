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
  photo_crop_zoom: number | null;
  photo_crop_x: number | null;
  photo_crop_y: number | null;
  black_and_white: 0 | 1 | null;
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
   * known yet. At most the frame's size (its nominal size - the print it
   * takes behind the glass, not the outside of its moulding). */
  openingWidthMm: number | null;
  openingHeightMm: number | null;
  /** When the frame's current photo was assigned (ISO 8601, UTC), or null
   * when it has none. Changes with every new photo, so clients can use it
   * to tell whether a photo they already downloaded is still current. The
   * image itself is at GET /frames/:id/photo. */
  photoAssignedAt: string | null;
  /** How the photo is cropped to the opening's shape (see
   * migrations/0005_photo_crops.sql), or null for the default: centred,
   * not zoomed. Cleared whenever the photo changes. */
  photoCrop: PhotoCrop | null;
  /** Whether the photo shows (and prints) in black and white: true or
   * false, or null to follow its set's default (see FrameSet). */
  blackAndWhite: boolean | null;
}

/** Which part of a frame's photo shows: the photo scaled to just cover the
 * opening, zoomed by `zoom` (at least 1), with `x`/`y` from -1 (left/top
 * edge) through 0 (centre) to 1 (right/bottom edge). */
export interface PhotoCrop {
  zoom: number;
  x: number;
  y: number;
}

/** A photo a frame held before (see migrations/0007_photo_history.sql),
 * as stored in D1. */
export interface PhotoHistoryRow {
  id: number;
  frame_id: number;
  photo_key: string;
  photo_content_type: string;
  assigned_at: string;
  removed_at: string;
  crop_zoom: number | null;
  crop_x: number | null;
  crop_y: number | null;
}

/** A photo a frame held before, as returned by the API: it was in frame
 * `frameId` from `assignedAt` (its photoAssignedAt then) until `removedAt`
 * (ISO 8601, UTC), cropped as `photoCrop` says. The image itself is at
 * GET /photo-history/:id/photo. */
export interface PhotoHistoryEntry {
  id: number;
  frameId: number;
  assignedAt: string;
  removedAt: string;
  photoCrop: PhotoCrop | null;
}

/** A set of frames hung together on one wall. */
export interface FrameSet {
  id: number;
  name: string;
  /** Its frames' photos show in black and white unless a frame says
   * otherwise (Frame.blackAndWhite). */
  blackAndWhite: boolean;
}

/** A set as stored in D1. */
export interface SetRow {
  id: number;
  name: string;
  black_and_white: 0 | 1;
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
