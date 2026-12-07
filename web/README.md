# trail-web

The React single-page app for Trail. It has a live log page with a chat over the app's logs, a trace list, and a trace waterfall with a span inspector. Development and tests can seed synthetic logs and traces; the live demo generates its own logs and traces.

## Run

From the repo root, copy `.env.development.example` to `.env.development`, run `snails migrate apply`, and install dependencies once:

```sh
cp .env.development.example .env.development
snails migrate apply
npm --prefix web ci
```

Then keep `bin/dev` running and start this UI:

```sh
cd web
npm run dev
```

Open `http://127.0.0.1:5173`. The default route is `/logs`; the list lives at `/traces`, and a trace opens at `/traces/<trace-id>`. `/chat` redirects to `/logs` for old links. The UI calls the API at `http://127.0.0.1:3000` directly, so no Vite proxy is involved. It starts a demo session automatically; there is no login page. With the app running, `bin/seed-demo-logs` from the repo root seeds the development/test chat logs, and `bin/seed` posts the 20-trace fixture; the live demo runs neither. Development uses the in-app mock agent, so the agent chat does not need the private service.

## Build

```sh
npm run build
```

The static output is `dist/`. A production build requires `VITE_API_BASE_URL` because the static UI and API use separate origins, and `VITE_DEMO_OPERATOR_TOKEN` because the UI starts a demo session. The token is public and must match `TRAIL_OPERATOR_TOKEN`. The API's `TRAIL_CORS_ORIGINS` must include the site origin, and the host must serve `index.html` for unknown paths. `web/public/_redirects` provides that rule for Cloudflare Pages.

## Test

```sh
npm test           # Vitest + Playwright
npm run test:unit  # pure functions only
npm run test:e2e   # browser flow only
```

`npm run test:e2e` starts the real native app (building it once if needed), applies migrations to a fresh SQLite file in `$TMPDIR`, seeds the demo logs and an OTLP fixture, uses the in-app mock agent, and drives the log page, the chat, the answer trace link, the list, and the waterfall through Vite. It needs the pinned snails CLI on `PATH`, `python3`, and `npx playwright install chromium`.

## Environment

| Name | Default | Meaning |
|---|---|---|
| `VITE_API_BASE_URL` | local `http://127.0.0.1:3000` | API origin; required for a production build |
| `VITE_DEMO_OPERATOR_TOKEN` | `trail-demo-default-token` | Public demo token sent to `POST /v1/session`; must match `TRAIL_OPERATOR_TOKEN` |

Copy `.env.example` to `.env` for local overrides. `.env` files are not committed.
