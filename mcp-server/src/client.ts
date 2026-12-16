/// The only place in this package that makes network calls - every
/// operation here is a single HTTP request to the Imprimur backend (a
/// Cloudflare Worker, see ../backend/src/index.ts for the routes), the
/// same REST API the Flutter app's FrameService talks to (see
/// ../lib/services/frame_service.dart, which this mirrors). This
/// package never touches D1/Cloudflare directly.

export type Unit = 'in' | 'cm';

/** A frame as the backend returns it. Sizes/positions are millimetres. */
export interface Frame {
  id: number;
  name: string;
  widthMm: number;
  heightMm: number;
  unit: Unit;
  setId: number | null;
  xMm: number | null;
  yMm: number | null;
  /** The photo opening (inside the mat, centred), or both null if unknown. */
  openingWidthMm: number | null;
  openingHeightMm: number | null;
  /** When the frame's current photo was assigned (ISO 8601), or null. */
  photoAssignedAt: string | null;
  /** How the photo is cropped to the opening (chosen in the app), or null
   * for the default: centred, not zoomed. Absent from older backends. */
  photoCrop?: { zoom: number; x: number; y: number } | null;
  /** Black and white (true) or colour (false), or null: as its set.
   * Absent from older backends. */
  blackAndWhite?: boolean | null;
}

/** A photo a frame held before its current one (GET /photo-history). */
export interface PhotoHistoryEntry {
  id: number;
  frameId: number;
  /** When it was put in the frame, and taken out (ISO 8601, UTC). */
  assignedAt: string;
  removedAt: string;
  photoCrop: { zoom: number; x: number; y: number } | null;
}

export interface FrameSet {
  id: number;
  name: string;
  /** Its frames' photos are black and white unless a frame says otherwise.
   * Absent from older backends. */
  blackAndWhite?: boolean;
}

/** Fields accepted when updating a set (see PATCH /sets/:id). */
export interface SetChanges {
  name?: string;
  blackAndWhite?: boolean;
}

/** Fields accepted when creating a frame (see POST /frames). */
export interface NewFrame {
  name: string;
  widthMm: number;
  heightMm: number;
  unit: Unit;
  setId?: number | null;
  xMm?: number;
  yMm?: number;
  /** Both or neither. */
  openingWidthMm?: number;
  openingHeightMm?: number;
  /** null (the default): as its set. */
  blackAndWhite?: boolean | null;
}

/** Fields accepted when updating a frame (see PATCH /frames/:id). The
 * opening's width and height go together; both null clears it. */
export type FrameChanges = Partial<Omit<NewFrame, 'setId' | 'openingWidthMm' | 'openingHeightMm'>> & {
  setId?: number | null;
  openingWidthMm?: number | null;
  openingHeightMm?: number | null;
};

export class ImprimurApiError extends Error {
  constructor(
    message: string,
    readonly status: number,
  ) {
    super(message);
    this.name = 'ImprimurApiError';
  }
}

export interface ImprimurClientConfig {
  backendUrl: string;
  passphrase: string;
  fetchImpl?: typeof fetch;
}

export class ImprimurClient {
  private readonly baseUrl: string;
  private readonly passphrase: string;
  private readonly fetchImpl: typeof fetch;

  constructor(config: ImprimurClientConfig) {
    this.baseUrl = config.backendUrl.endsWith('/')
      ? config.backendUrl.slice(0, -1)
      : config.backendUrl;
    this.passphrase = config.passphrase;
    // Cloudflare Workers' global fetch throws "Illegal invocation" if
    // called detached from globalThis - bind it explicitly (Node doesn't
    // care, so this only shows up under the real Workers runtime).
    this.fetchImpl = config.fetchImpl ?? fetch.bind(globalThis);
  }

  private get headers(): Record<string, string> {
    return {
      Authorization: `Bearer ${this.passphrase}`,
      'Content-Type': 'application/json',
    };
  }

  private async errorMessage(response: Response, fallback: string): Promise<string> {
    try {
      const body = (await response.clone().json()) as unknown;
      if (body && typeof body === 'object' && 'error' in body && typeof body.error === 'string') {
        return body.error;
      }
    } catch {
      // Not JSON - fall through to the generic message.
    }
    // Includes the request URL/status/body so a misconfigured BACKEND_URL
    // (or a Cloudflare-edge page that isn't from our own code) is visible
    // directly in the tool error.
    let bodyText = '';
    try {
      bodyText = (await response.clone().text()).slice(0, 300);
    } catch {
      // Body already consumed or unreadable - omit it.
    }
    return `${fallback} (${response.status} from ${response.url}) body=${JSON.stringify(bodyText)}`;
  }

  /** One request; throws ImprimurApiError on a non-2xx answer. */
  private async request<T>(method: string, path: string, fallback: string, body?: unknown): Promise<T> {
    const response = await this.fetchImpl(`${this.baseUrl}${path}`, {
      method,
      headers: this.headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (!response.ok) {
      throw new ImprimurApiError(await this.errorMessage(response, fallback), response.status);
    }
    return (response.status === 204 ? undefined : await response.json()) as T;
  }

  /** Verifies the URL/passphrase actually reach an Imprimur backend. */
  async health(): Promise<boolean> {
    try {
      const response = await this.fetchImpl(`${this.baseUrl}/health`, { headers: this.headers });
      return response.status === 200;
    } catch {
      return false;
    }
  }

  // --- Frames ---------------------------------------------------------------

  /** Every frame, sorted by name. */
  listFrames(): Promise<Frame[]> {
    return this.request('GET', '/frames', 'Could not load frames.');
  }

  /** Adds a frame and returns it with its new id (and, in a set, its position). */
  addFrame(frame: NewFrame): Promise<Frame> {
    return this.request('POST', '/frames', 'Could not add the frame.', frame);
  }

  updateFrame(id: number, changes: FrameChanges): Promise<Frame> {
    return this.request('PATCH', `/frames/${id}`, 'Could not save the frame.', changes);
  }

  deleteFrame(id: number): Promise<void> {
    return this.request('DELETE', `/frames/${id}`, 'Could not delete the frame.');
  }

  /** Takes the photo out of a frame, into its history; returns the frame.
   * (Photos are assigned from the app, which uploads the image itself.) */
  removeFramePhoto(id: number): Promise<Frame> {
    return this.request('DELETE', `/frames/${id}/photo`, 'Could not remove the photo.');
  }

  // --- Photo history --------------------------------------------------------

  /** The photos a frame, or every frame of a set, held before, most
   * recently removed first. */
  listPhotoHistory(filter: { frameId: number } | { setId: number }): Promise<PhotoHistoryEntry[]> {
    const query = 'frameId' in filter ? `frameId=${filter.frameId}` : `setId=${filter.setId}`;
    return this.request('GET', `/photo-history?${query}`, 'Could not load the photo history.');
  }

  /** Puts a past photo back in its frame (the current one moves into the
   * history); returns the frame. */
  putBackPhoto(historyId: number): Promise<Frame> {
    return this.request('POST', `/photo-history/${historyId}/restore`, 'Could not put the photo back.');
  }

  // --- Sets -----------------------------------------------------------------

  /** Every set, sorted by name. */
  listSets(): Promise<FrameSet[]> {
    return this.request('GET', '/sets', 'Could not load sets.');
  }

  addSet(name: string, blackAndWhite?: boolean): Promise<FrameSet> {
    return this.request('POST', '/sets', 'Could not add the set.', {
      name,
      ...(blackAndWhite === undefined ? {} : { blackAndWhite }),
    });
  }

  /** Renames a set and/or changes its black-and-white default. */
  updateSet(id: number, changes: SetChanges): Promise<FrameSet> {
    return this.request('PATCH', `/sets/${id}`, 'Could not update the set.', changes);
  }

  /** Deletes a set; its frames are kept, without a set. */
  deleteSet(id: number): Promise<void> {
    return this.request('DELETE', `/sets/${id}`, 'Could not delete the set.');
  }
}
