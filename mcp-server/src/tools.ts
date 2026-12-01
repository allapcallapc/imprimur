import type { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import type { CallToolResult } from '@modelcontextprotocol/sdk/types.js';
import { z } from 'zod';

import { ImprimurApiError, type ImprimurClient } from './client.js';

function textResult(data: unknown): CallToolResult {
  return { content: [{ type: 'text', text: JSON.stringify(data, null, 2) }] };
}

function errorResult(error: unknown): CallToolResult {
  const message = error instanceof ImprimurApiError ? `${error.message} (HTTP ${error.status})` : String(error);
  return { content: [{ type: 'text', text: message }], isError: true };
}

/**
 * Registers every Imprimur tool on `server`, backed by `client` (a thin REST
 * wrapper around the Cloudflare Worker backend - see client.ts). Mirrors
 * lib/services/frame_service.dart's surface.
 */
export function registerImprimurTools(server: McpServer, client: ImprimurClient): void {
  server.registerTool(
    'list_frames',
    {
      title: 'List frames',
      description: 'Lists every frame tracked in Imprimur, sorted by name.',
      annotations: { readOnlyHint: true },
    },
    async (): Promise<CallToolResult> => {
      try {
        return textResult(await client.listFrames());
      } catch (error) {
        return errorResult(error);
      }
    },
  );

  server.registerTool(
    'add_frame',
    {
      title: 'Add frame',
      description: 'Adds a new picture frame on the wall, e.g. "Living room". Returns it with its new id.',
      inputSchema: {
        name: z.string().min(1).max(100).describe('Frame name, e.g. "Living room".'),
      },
    },
    async ({ name }): Promise<CallToolResult> => {
      try {
        return textResult(await client.addFrame(name));
      } catch (error) {
        return errorResult(error);
      }
    },
  );
}
