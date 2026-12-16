# Imprimur MCP server

An [MCP](https://modelcontextprotocol.io) server that exposes the Imprimur
backend (see `../backend/README.md`) as tools for an LLM client (Claude
Desktop, Claude Code, etc.) - "list my sets", "add an 8x10 in frame to
the living room wall", "move the dog frame 2 in to the left", and so on.

It's a Cloudflare Worker, same as `../backend/` - deployed once, reachable
by URL, no local process to keep running. Like the Flutter app, it only
ever speaks HTTP to the backend Worker (`src/client.ts` mirrors
`../lib/services/frame_service.dart`) - it has no direct D1/Cloudflare
access of its own.

## Auth

There's no separate secret for this Worker. The passphrase you configure
your MCP client with (the same one you'd enter on the app's connect
screen) is forwarded as-is on every backend request this session makes -
the Worker itself never stores or validates it. A wrong passphrase
surfaces as a normal 401 from the backend, turned into an MCP tool error.

## Talking to the backend: a service binding, not a plain fetch()

Staging/production route to `../backend` through a Cloudflare **service
binding** (`wrangler.toml`'s `[[env.staging.services]]`/
`[[env.production.services]]`, consumed in `src/worker.ts`), not a normal
`fetch()` to `BACKEND_URL`. Cloudflare blocks a Worker from `fetch()`-ing
another Worker's bare `*.workers.dev` URL directly - it fails with a 404
whose body is `error code: 1042`, which only ever shows up once deployed
(local dev's `BACKEND_URL` is a plain `http://localhost` address, which a
normal `fetch()` reaches fine, so this is easy to miss until staging).
`BACKEND_URL` is still read for path construction either way - only the
underlying transport changes.

If you ever see a tool fail with a bare 404 whose body contains
`error code: 1042` after deploying, this is almost certainly it: check
that the service binding in `wrangler.toml` is present for that
environment and that its `service` name matches the backend Worker's
actual deployed name (`imprimur-api-staging` / `imprimur-api-production`).

## One-time deploy setup

```
cd mcp-server
pnpm install
```

`wrangler.toml` needs one thing per environment: the backend Worker's URL
(not secret, just deployment-specific - see its own comment for why this
one isn't gitignored the way `../backend/wrangler.toml` is).

- **Local dev**: already points at `http://localhost:8787` (`wrangler
  dev`'s default, matching `../backend/README.md`'s local setup).
- **Staging/production**: once `../backend` has been deployed to that
  environment, replace `REPLACE_WITH_STAGING_BACKEND_URL` /
  `REPLACE_WITH_PRODUCTION_BACKEND_URL` in `wrangler.toml` with the real
  `*.workers.dev` URL, then:

  ```
  pnpm run deploy:staging
  pnpm run deploy:production
  ```

  CI (`.github/workflows/mcp-server-deploy.yml`) does this automatically
  instead, from two repo **variables** (not secrets, since the URL isn't
  sensitive) - `MCP_STAGING_BACKEND_URL` / `MCP_PRODUCTION_BACKEND_URL`
  (Settings > Secrets and variables > Actions > Variables) - reusing the
  same `CLOUDFLARE_API_TOKEN`/`CLOUDFLARE_ACCOUNT_ID` repo secrets
  `../backend` already needs.

## Adding it to your MCP client

Once deployed, point your client at `https://<worker-url>/mcp` with the
passphrase as a bearer token. For Claude Code:

```
claude mcp add --transport http imprimur https://imprimur-mcp-staging.<your-subdomain>.workers.dev/mcp \
  --header "Authorization: Bearer <your passphrase>"
```

For Claude Desktop (`claude_desktop_config.json`) or `.mcp.json`:

```json
{
  "mcpServers": {
    "imprimur": {
      "url": "https://imprimur-mcp-staging.<your-subdomain>.workers.dev/mcp",
      "headers": { "Authorization": "Bearer <your passphrase>" }
    }
  }
}
```

`GET /health` (no auth needed) is there to sanity-check the deployment
itself is reachable, same check the connect screen and backend both use.

## Tools

| Tool | Backend route | Notes |
| --- | --- | --- |
| `list_sets` | `GET /sets` + `GET /frames` | Every set with its frames and their layout, plus the frames without a set. |
| `add_set` | `POST /sets` | Returns the new set with its id. Colour unless `blackAndWhite` is true. |
| `rename_set` | `PATCH /sets/:id` | Kept for older clients: `update_set` does this too. |
| `update_set` | `PATCH /sets/:id` | Renames it and/or changes whether its photos are black and white by default. |
| `delete_set` | `DELETE /sets/:id` | Its frames are kept, without a set. |
| `list_frames` | `GET /frames` | Every frame, sorted by name, with `photoAssignedAt` (null: no photo). |
| `add_frame` | `POST /frames` | Returns the new frame with its id. |
| `update_frame` | `PATCH /frames/:id` | Only the fields given change. `blackAndWhite`: true, false, or null to follow its set. |
| `delete_frame` | `DELETE /frames/:id` | Deletes its photo and photo history too. |
| `remove_frame_photo` | `DELETE /frames/:id/photo` | Photos are assigned in the app, which uploads the image; here they can be seen and taken out (into the frame's photo history). |
| `list_photo_history` | `GET /photo-history` + `GET /frames` | A frame's (`frameId`) or a set's (`setId`) past photos, with when each was in its frame. |
| `put_back_photo` | `POST /photo-history/:id/restore` | Puts a past photo back in its frame; the current one moves into the history. Past photos are deleted for good only in the app. |

## Local development

```
pnpm run dev        # wrangler dev on http://localhost:8787 by default (see wrangler.toml)
pnpm test           # vitest - client.test.ts mocks fetch; tools.test.ts drives a
                     # real MCP Client/Server over an in-memory transport; worker.test.ts
                     # drives a real MCP Client + StreamableHTTPClientTransport straight
                     # into the Worker's fetch handler (auth gate, routing, HTTP framing)
pnpm run typecheck
```

`pnpm run dev` starts the *real* Workers runtime (workerd via `wrangler
dev`), not a Node polyfill - worth testing against directly before
deploying, since some runtime behavior only shows up there (e.g.
Cloudflare's `fetch` throws if called detached from `globalThis`, which
Node's `fetch` happily allows - `src/client.ts` binds it explicitly for
exactly this reason). Point it at `../backend`'s own local dev server
(`cd ../backend && pnpm run dev`) running at the default
`http://localhost:8787`.
