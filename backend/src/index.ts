import { Hono } from "hono";
import { cors } from "hono/cors";
import { requirePassphrase } from "./auth";
import type { Bindings, FrameRow } from "./types";

// Initial scaffold: just enough of an API to prove the app <-> backend <->
// MCP wiring end to end. The real model (frame sizes, assigned
// photos) replaces/extends this.

const MAX_NAME_LENGTH = 100;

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
    allowMethods: ["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
  }),
);
app.use("*", requirePassphrase);

// `app` lets clients tell an Imprimur backend apart from the other apps'
// backends (Frawly, Hisso...) that answer /health the same way.
app.get("/health", (c) => c.json({ ok: true, app: "imprimur" }));

app.get("/frames", async (c) => {
  const { results } = await c.env.DB.prepare(
    "select id, name from frames order by name collate nocase asc, id asc",
  ).all<FrameRow>();
  return c.json(results);
});

app.post("/frames", async (c) => {
  const body = await c.req.json().catch(() => null);
  const name = typeof body?.name === "string" ? body.name.trim() : "";
  if (!name) {
    return c.json({ error: "Name must not be empty." }, 400);
  }
  if (name.length > MAX_NAME_LENGTH) {
    return c.json(
      { error: `Name must be at most ${MAX_NAME_LENGTH} characters.` },
      400,
    );
  }
  const row = await c.env.DB.prepare(
    "insert into frames (name) values (?) returning id, name",
  )
    .bind(name)
    .first<FrameRow>();
  return c.json(row, 201);
});

export default app;
