/// The only place in this package that makes network calls - every
/// operation here is a single HTTP request to the Imprimur backend (a
/// Cloudflare Worker, see ../backend/src/index.ts for the routes), the
/// same REST API the Flutter app's FrameService talks to (see
/// ../lib/services/frame_service.dart, which this mirrors). This
/// package never touches D1/Cloudflare directly.

export interface Frame {
  id: number;
  name: string;
}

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

  /** Verifies the URL/passphrase actually reach a Imprimur backend. */
  async health(): Promise<boolean> {
    try {
      const response = await this.fetchImpl(`${this.baseUrl}/health`, { headers: this.headers });
      return response.status === 200;
    } catch {
      return false;
    }
  }

  /** Every frame, sorted by name. */
  async listFrames(): Promise<Frame[]> {
    const response = await this.fetchImpl(`${this.baseUrl}/frames`, { headers: this.headers });
    if (!response.ok) {
      throw new ImprimurApiError(await this.errorMessage(response, 'Could not load frames.'), response.status);
    }
    return (await response.json()) as Frame[];
  }

  /** Adds an frame and returns it with its new id. */
  async addFrame(name: string): Promise<Frame> {
    const response = await this.fetchImpl(`${this.baseUrl}/frames`, {
      method: 'POST',
      headers: this.headers,
      body: JSON.stringify({ name }),
    });
    if (!response.ok) {
      throw new ImprimurApiError(await this.errorMessage(response, 'Could not add the frame.'), response.status);
    }
    return (await response.json()) as Frame;
  }
}
