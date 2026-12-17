# CLAUDE.md

Guidance for Claude Code when working in this repository.

## PR titles must follow Conventional Commits

Releases are automated by [release-please](https://github.com/googleapis/release-please-action) (`.github/workflows/release-please.yml`), which decides the next version and writes the changelog by parsing commit messages - specifically the PR title, since PRs are squash-merged into a single commit.

Every PR title must start with one of:

- `fix: ...` - bug fix, bumps the patch version (0.1.0 -> 0.1.1)
- `feat: ...` - new feature, bumps the minor version (0.1.0 -> 0.2.0)
- `feat!: ...` or `fix!: ...` - breaking change, bumps the major version (0.1.0 -> 1.0.0)
- `chore: ...`, `refactor: ...`, `docs: ...`, `test: ...`, `ci: ...` - no version bump, but still recorded

A PR title without one of these prefixes won't be picked up by release-please at all - the change merges normally but is invisible to the changelog/version bump.

## Release flow

1. Merging a correctly-titled PR updates release-please's running "Release PR" (changelog + next version).
2. Merging that Release PR is the only manual release step: it creates the release as a draft, `release-apk.yml` builds the APK and attaches it, then publishes the release; the same `release-please.yml` run then deploys production: the web build (`deploy.yml`), the backend and the MCP server. Every deploy workflow can also be run by hand from the Actions tab ("Run workflow").
3. Do not create GitHub Releases manually via the UI, and do not push tags directly - either bypasses release-please's version tracking and can conflict with GitHub's immutable-releases restriction (once a tag name has been used by a published release, it can never have a release re-attached to it, even if that release is deleted).

## Architecture: the app never talks to the data layer directly

The Flutter app (`lib/`) only ever speaks HTTP to a small backend-for-frontend
(`backend/`: a Cloudflare Worker running Hono, backed by D1/SQLite) - it has
no Supabase/Postgres/D1 client embedded in it, and no direct database
credentials. `lib/services/frame_service.dart` is the *only* place that
calls the Worker's data routes, and every call is a REST request
(`GET/POST/PATCH/DELETE`, see `backend/src/index.ts` for the routes;
`BackendConnection` only checks `GET /health` before connecting). The one
network call that isn't to the Worker is `lib/services/update_service.dart`,
which asks GitHub's releases for a newer APK on Android. This
means the storage layer can change again later (D1 -> something else)
without the app changing at all beyond `FrameService`.

### Auth model

Single-user, not multi-tenant: one shared passphrase (`API_PASSPHRASE`, a
Wrangler secret - see `backend/README.md`) checked on every request
(`backend/src/auth.ts`). There's no sign-up/sign-in flow and no per-user
data isolation - this is intentionally "just for me," not a shared product.

The app itself never bakes a backend URL or passphrase into a build. Instead:

- `lib/services/backend_connection.dart` (`BackendConnection`) holds the
  currently-connected backend's URL + passphrase, persisted on-device via
  `flutter_secure_storage`.
- `lib/screens/connect_screen.dart` is shown whenever `BackendConnection` has
  nothing saved (first launch, or after disconnecting) - it verifies the
  URL/passphrase actually reach an Imprimur backend (`GET /health`) before
  saving them.
- The settings screen (`lib/screens/settings_screen.dart`, the home
  screen's ⚙ button) shows the connected backend's URL and has a
  **Disconnect** button (it also shows the app version and, on Android,
  a **Check for updates** button), so you can switch backends
  (e.g. staging -> production) from within the app itself, not just at
  build time.
- `env/*.json`'s `BACKEND_URL` only *pre-fills* the connect screen's URL
  field for convenience (see `lib/config/backend_config.dart`) - it's never
  auto-connected, and the passphrase is never in `env/*.json` at all.

### Two environments: staging and production

Mirrors Frawly's prod/staging split: two D1 databases behind
one Worker (`backend/wrangler.toml.example`'s `[env.staging]`/`[env.production]`
- the real `wrangler.toml` is gitignored, see its own comment):

- `main` branch deploys are the staging preview app, pointed at the
  `imprimur-api` Worker's `staging` environment (`env/staging.json`).
- Published releases deploy the production app, pointed at the
  `production` environment (`env/prod.json`).
- `backend-deploy.yml` deploys the Worker: `staging` on every push to
  `main` AND on every PR that touches `backend/**` (so a migration/deploy
  problem surfaces on the PR itself, against the real Cloudflare account,
  rather than only after merging), `production` right after every
  release - see `backend/README.md` for the one-time Cloudflare setup this
  needs (`CLOUDFLARE_API_TOKEN`/`CLOUDFLARE_ACCOUNT_ID` repo secrets).

### Schema changes: D1 migrations, applied by CI

D1 migrations (`backend/migrations/*.sql`) run through `wrangler d1
migrations apply`, which `backend-deploy.yml` calls automatically against
the right environment before every deploy - so merging a PR that adds a migration is enough for
it to reach staging/prod; nobody has to remember a separate manual step.

### mcp-server/: another REST client, not another way into the data

`mcp-server/` (see its own README) exposes the backend as MCP tools for an
LLM client, deployed as its own Cloudflare Worker (reachable by URL, no
local process to run) - a third Worker alongside `imprimur-api`'s
staging/production, with its own `wrangler.toml`/deploy workflow. It's a
peer of the Flutter app, not a shortcut around it: like
`lib/services/frame_service.dart`, `mcp-server/src/client.ts` only ever
speaks the Worker's REST API (no direct D1 access), so a new capability
here means a new/changed Worker route (see the CLAUDE.md rule below) plus
a matching client method and tool - not a separate data path.

### Avoid a new endpoint/migration when the existing ones can do the job

Prefer expressing a new client need as a call to an existing Worker route,
or a small addition to one, over a new bespoke endpoint - and prefer a
single plain statement over reaching for D1's `.batch()` transaction unless
the operation genuinely needs several statements to succeed or fail
together.

## Current state: frames and sets

Frames have a name and a size, and can belong to a **set** (a group
of frames hung together on one wall). Sizes and positions are stored in
millimetres; each frame remembers the unit its size was typed in (`in` or
`cm`) only for display. A frame's size is its *nominal* size - the print it
takes behind the glass, as sold ("an 8 × 10 frame") - not the outside of its
moulding: a print cut to the whole frame is that size. (The code still
calls it the "outer" size, e.g. `outerSizeOf`: outer as opposed to the
opening.) A frame can also have a **photo opening** (migration
0004): the window the photo shows through, inside the mat if there is one,
centred in the frame - the area a print has to cover. It's optional (both
sides or neither, at most the frame's size; `opening_too_large` otherwise),
and the wall draws a mat around it with the photo only inside it. A frame in a set has a position (its top-left
corner, from the set's top-left corner) so the set screen can draw the
wall to scale and let you drag frames into place
(`lib/widgets/wall_canvas.dart`, snapping maths in
`lib/models/wall_layout.dart`). Routes: `GET/POST /sets`,
`PATCH/DELETE /sets/:id`, `GET/POST /frames`, `PATCH/DELETE /frames/:id`,
`PUT/GET/DELETE /frames/:id/photo`, `GET /photo-history`,
`GET /photo-history/:id/photo`, `POST /photo-history/:id/restore`,
`DELETE /photo-history/:id`.

### Photos: R2, behind the Worker

A frame can hold one photo. The image itself is stored in an R2 bucket
(`PHOTOS` binding, one bucket per environment - see
`backend/wrangler.toml.example`), never in D1: the frame row only keeps its
R2 key, image type and `photo_assigned_at` (migration 0003). The bucket is
private; the app uploads (`PUT`, the raw image bytes with a
`Content-Length`, up to 25 MB) and downloads (`GET`) through the Worker
like any other route, behind the passphrase. The type is sniffed from the
bytes: JPEG, PNG or WebP. HEIC is refused with a clear message because most
browsers and older Android can't show it (converting it on the phone is a
possible later step). Every new photo gets a new key; a replaced or
removed photo moves into the frame's history (below) and keeps its object.
Objects are deleted in the background (`waitUntil`) once nothing uses them
any more - a history entry deleted, or the frame - so an R2 hiccup never
fails a request whose database change already happened. The API exposes only `photoAssignedAt`, which
changes with every photo: `FrameService.photo` caches downloads by it, in
a least-recently-used cache capped at about 64 MB, and `FramePhoto`
requests a photo once per photo, not on every rebuild (the wall rebuilds
on every drag movement), decoding it only as large as it's drawn.

The set screen has no ⋮ menu: chips under its title (**Print**,
**History**, **B&W**, an on/off chip) are always in view, and tapping the
set's name (with a ✎) opens a rename dialog that also has **Delete set**
(confirmed). A one-line hint above the wall shows until a frame has been
dragged once, then never again on that device (`HintStore`,
`lib/services/hint_store.dart`, in secure storage like the language).

In the app, tapping a frame (home list or set wall) opens its menu
(`showFrameActions` in `lib/screens/frame_actions.dart`): choose/replace
the photo from the gallery (`lib/services/photo_picker.dart`, full
resolution, never re-compressed since it will be printed), crop it,
remove it, or edit the frame. Photos are drawn inside the frames on the
wall (`lib/widgets/frame_photo.dart`), cropped as chosen.

### Crops: which part of the photo shows

The crop screen (`lib/screens/crop_screen.dart`) chooses which part of a
photo shows in its opening (else the whole frame): drag to move, pinch or
the slider to zoom. It also says how many pixels per inch the print would
get, and warns under 150. A crop (migration 0005, `PhotoCrop` in
`lib/models/frame.dart`) is `{ zoom, x, y }`: the photo scaled to just
cover the opening, zoomed by `zoom` (at least 1), with `x`/`y` from -1
(left/top edge) to 1 (right/bottom) - exactly Flutter's `BoxFit.cover` +
`Alignment`, then a scale about that alignment point, which is how
`FramePhoto` draws it. So it needs no image size, can't point outside the
photo, and survives the opening changing shape. `null` is the default
(centred, not zoomed). It's set with `PATCH /frames/:id`'s `photoCrop`,
which must come with the `photoAssignedAt` of the photo it was made for
(else 409 `photo_changed`), and is cleared whenever the photo changes.

### Black and white

A set has a default (`blackAndWhite`, false: colour - migration 0006),
switched from the set screen's **B&W** chip, and a frame can override it
(`blackAndWhite` true or false, or null to follow its set; colour for a
frame in no set), from the frame dialog's **Photo** choice.
`Frame.showsBlackAndWhite(setDefault:)` combines them, and `FramePhoto`
draws the photo through a greyscale `ColorFilter` (0.30 red, 0.59 green,
0.11 blue, the same weights printing uses, so screen and print agree) - on the wall, the home screen, the frame menu, the crop screen and
the print screen. The stored photo is never changed, so going back to
colour loses nothing. `PATCH /sets/:id` now takes `name` and/or
`blackAndWhite`; the MCP server gained `update_set` (`rename_set` stays).

### Printing: an exact-size PDF

The set screen's **Print** chip and a frame's menu (**Print
photo**) open the print screen (`lib/screens/print_screen.dart`): tick the
photos, choose Letter (the default), A4 or a page per photo (for a print
shop), and **Create PDF** builds it in the background (`compute`) and hands
it to the share sheet (`PdfSharer`, `printing`'s `sharePdf`; a download on
the web). Each photo shows its printed size and pixels per inch (a warning
under 150), and one too large for the paper either way round is flagged:
it gets a page of its own. Everything happens on the device - no new route.

Each photo is printed at its opening plus 3 mm on every side
(`Frame.printSizeMm`, `printBleedMm`), so a slightly off cut never shows a
white edge (a frame without an opening: the whole frame, no extra). The
opening shows exactly what the crop screen showed, with the photo reaching
on into the extra (`photoRectOnPrint`: only where the photo has nothing
more past an edge is it enlarged or slid, by at most the 3 mm). For a
frame with a mat, **Cut to the whole frame** (on by default) cuts the print
to the frame's size instead, the photo centred where the opening is and
white around it, so it fills the frame like its paper insert, already
centred (`PrintCut` in `lib/models/print_layout.dart`); its cut line and
label are then printed on it, in the white hidden by the mat, which takes
less paper (a whole 8 × 10 fits on Letter). It's grey when it shows grey,
with cut marks at its corners and "name · printed size" under it to check
with a ruler; the screen says to print at 100% ("Actual
size"). `lib/models/print_layout.dart` packs the photos in rows, the
largest first, each turned whichever way keeps the row lowest; and
`lib/services/print_sheet.dart` draws the PDF with the `pdf` package: a
JPEG is embedded byte for byte (once, however many frames show it), PNG
and WebP losslessly, never shrunk; cropping is a clip. A black and white
photo is decoded and embedded as a lossless greyscale image (not a PDF
blend mode, which some printers and print shops ignore).

### Photo history: which photo was in which frame

Replacing or removing a frame's photo moves it into `photo_history`
(migration 0007, in the same `.batch()` as the frame's change): its R2
key, type, crop, and when it was in the frame (`assigned_at`, its
`photo_assigned_at` then, to `removed_at`). Kept forever, until deleted
one by one or with the frame. History starts with that migration: photos
replaced before it aren't in it. `GET /photo-history?frameId=` (or
`?setId=`: every frame now in that set) lists them, most recently removed
first; `GET /photo-history/:id/photo` downloads one; `POST
/photo-history/:id/restore` puts one back with its crop (a new
`photoAssignedAt`; the current photo moves into the history, and the
entry stays as the record of its earlier time there, so one image can be
in several entries); `DELETE /photo-history/:id` deletes an entry, and its
object once no frame or other entry uses it. Unknown or deleted entries
are 404 `history_not_found`.

In the app, a frame's menu has **History** (`lib/screens/photo_history_screen.dart`):
each past photo, cropped and grey as the frame shows it, with its dates,
**Put back** and **Delete** (confirmed). The set screen's **History**
chip opens a timeline under the wall (`lib/widgets/wall_timeline.dart`)
with a stop each time a photo in the set changed (`wallEvents` in
`lib/models/photo_history.dart`: added, replaced or removed - changes
within 2 seconds are one stop, as a replacement's archive and new photo
are a few milliseconds apart), grouped under half years ("Jul–Dec 2026").
Each stop draws the wall read-only right after that change (`frameAt`),
the frames that changed highlighted and a caption saying what changed;
frames are where they hang now (moves aren't recorded). It opens on the
latest change, until **Back to today**. No route of its own: it's the
set's `GET /photo-history?setId=` plus the frames' current photos. `FrameService.historyPhoto` caches past
photos with the current ones; putting one back reuses its bytes. The MCP
server has `list_photo_history` and `put_back_photo`.

## Languages: English and French

Every UI string lives in `lib/l10n/app_en.arb` (the template, with a
description for each) and its French translation `lib/l10n/app_fr.arb`;
Flutter's gen-l10n (`l10n.yaml`, run by `flutter pub get`/`flutter test`)
generates `AppLocalizations` next to them. A new string goes in both ARB
files - never a literal in a widget - and is read with `context.l10n.x`
(`lib/l10n/l10n.dart`, which also formats frame sizes with the language's
decimal separator and unit, e.g. "8,5 × 11 po", and turns service errors
into messages).

By default the app follows the device's language (the phone's on
Android, including Android 13+'s per-app language,
`android/app/src/main/res/xml/locales_config.xml`; the browser's on the
web): French for any `fr-*`, English otherwise. The settings screen's
**Language** picker overrides it, saved on the device
(`lib/services/language_setting.dart`).

Services stay language-free: they throw errors that say *what* failed
(`FrameServiceException.request`/`.code`, `UpdateCheckException.failure`)
and the UI says it in the user's language. The backend's errors are
`{ error, code? }`: `error` is English for people and the MCP server, and
the errors a user can hit carry a stable `code` (`photo_heic`,
`frame_not_found`... see `backend/src/index.ts`) that the app translates;
a new user-facing backend error needs a code and a message in both ARB
files.

## CI setup still to do on a fresh clone of this repo

Everything degrades gracefully until these exist (see each workflow's
comments). R2 must be enabled on the Cloudflare account (and the API token
needs R2 edit permission) before the backend deploys, since it binds the
photo buckets - see `backend/README.md`. `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
`D1_STAGING_DATABASE_ID`, `D1_PRODUCTION_DATABASE_ID` secrets plus the
`CLOUDFLARE_DEPLOY_ENABLED=true` variable (backend + MCP deploys);
`MCP_STAGING_BACKEND_URL`/`MCP_PRODUCTION_BACKEND_URL` variables;
`ANDROID_KEYSTORE_BASE64`/`ANDROID_KEYSTORE_PASSWORD`/`ANDROID_KEY_ALIAS`/
`ANDROID_KEY_PASSWORD` (release signing - debug-signed until then);
`CODECOV_TOKEN`. `RELEASE_PLEASE_TOKEN` (a PAT) is optional - nothing
depends on it.
