# Trail

Trail is the public snails demo. It shows a small chat-plus-SQL app: a private query agent answers questions about the app's own logs, the app runs the generated SQL on a read-only connection, and the trace of that work is shown next to the answer. The app also accepts OTLP/HTTP JSON traces at `POST /v1/traces`, stores one row per span in SQLite, and serves session-protected trace, log, and chat APIs. The React UI in `web/` has the live log stream and chat, the trace list, and the trace waterfall.

The HTTP API, routing, SQLite adapter, job queue, tracer, and OTLP exporter are snails. The chat BFF, log sink, demo logs, read-only SQL boundary, trace store, trace and log APIs, retention, session auth, and the React UI are this app's code.

The demo also shows app-owned session auth: the UI sends a public demo operator token to `POST /v1/session`, the server verifies it with `TRAIL_OPERATOR_TOKEN`, and the browser receives a signed JWT cookie. There is no login page; every visitor gets the shared demo account. The chat, trace, and log APIs require that session.

This is a public demo, not a production service. It has one shared demo account, a synthetic log seed for development/test, seven-day trace and log retention, and closed external ingest. It uses a single native binary and a SQLite queue; it is not an APM and has no accounts, real telemetry ingest, metrics, probes, or service map.

## Demo direction

The public demo is a small chat-plus-SQL app. A private query agent answers questions about the app's own logs; the app records its request, job, and app events, runs the generated SQL on a read-only connection, and shows the trace of that work next to the answer. Development and tests use a synthetic log seed and trace fixtures. The query agent engine is not in this repository; local development and tests use the in-app mock agent, and the live demo points the BFF at the private agent service.

A demo driver runs a real app workload every 30 seconds. It reads the app's own log and trace tables, enqueues `CountTraceSpansJob`, `DemoSlowJob`, and `DemoFailureJob`, and leaves normal, slow, and failed work in the log and trace streams. The session-protected `POST /demo/traffic` runs one cycle now. `GET /up` reports the newest log and trace so an operator can tell a quiet demo from a stale one. Test modes and the browser tests set `DEMO_DRIVER=0`.

## Live demo and source

- UI: <https://trail-demo.snails-rb.org>
- API: <https://trail-demo-api.snails-rb.org>
- Source: <https://github.com/snails-rb/trail-demo>
- Manual: [Tracing](https://snails-rb.org/manual/tracing/) and [Authentication](https://snails-rb.org/manual/authentication/)
- Bugs: demo issues in the source repository; framework issues in <https://github.com/snails-rb/snails/issues>

OTLP is the OpenTelemetry Protocol: the wire format OpenTelemetry SDKs and collectors use. A trace is the tree of work that shares a trace id, and each timed unit in that tree is a span. Trail stores one row per span; the model is `TraceSpan`. The demo's own traces are ordinary snails traces; the only special case is that the collector's own ingest and read requests, and the database queue's internal table queries, are kept out of the stream.

## Endpoints

| Method | Path | Purpose |
|---|---|---|
| `POST` | `/v1/session` | Demo session from the public operator token; sets the JWT cookie |
| `GET` | `/v1/session` | Session status |
| `DELETE` | `/v1/session` | Clear the session cookie |
| `POST` | `/v1/chat/conversations` | Create a chat conversation; session required |
| `GET` | `/v1/chat/conversations` | List conversations; session required |
| `GET` | `/v1/chat/conversations/:id` | Conversation messages; session required |
| `POST` | `/v1/chat/conversations/:id/messages` | Queue a chat message; session required |
| `POST` | `/internal/queries` | Read-only SQL for the private query agent; internal bearer token; server-to-server only |
| `POST` | `/v1/traces` | OTLP/HTTP JSON ingest; bearer token required |
| `GET` | `/traces` | Trace search and list for the Trail UI; session required |
| `GET` | `/traces/:id` | Trace detail for the waterfall; session required |
| `POST` | `/traces` | Trace workload: one app span, one database read, and one queued job; session required |
| `GET` | `/logs` | The app's own log rows for the live log stream; session required |
| `GET` | `/demo/work` | Loopback demo workload for the driver; operator token; 404 when proxied |
| `POST` | `/demo/traffic` | Run one demo driver cycle now; session required |
| `GET` | `/up` | Health check; the body also carries the demo freshness fields |

The UI starts a session automatically on first load. There is no login page; the public demo operator token only starts the shared demo account. The public deployment closes external OTLP ingest: the app answers 404 for proxied `/v1/traces` requests.

## Run locally

The app pins the snails CLI and core in `pins.toml`, and the UI needs Node 22 or newer (`web/.nvmrc` pins 26). Install the pinned CLI once if `snails version` does not report it:

```sh
pin="$(sed -n 's/^SNALS_REV="\(.*\)"$/\1/p' pins.toml)"
if [[ $pin =~ ^[0-9a-f]{40}$ ]]; then
  curl -fsSL https://raw.githubusercontent.com/snails-rb/snails/main/install.sh | bash -s -- --rev "$pin"
else
  curl -fsSL https://raw.githubusercontent.com/snails-rb/snails/main/install.sh | bash -s -- --version "$pin"
fi
export PATH="$HOME/.local/bin:$PATH"
```

One-time setup copies the local development settings, applies migrations, and installs the UI dependencies:

```sh
cp .env.development.example .env.development
snails migrate apply
npm --prefix web ci
```

If `storage/development.sqlite3` predates the current schema, remove it once and rerun `snails migrate apply`.

Then run the app and the UI in two terminals:

```sh
bin/dev
```

```sh
cd web && npm run dev
```

Open `http://127.0.0.1:5173`. The default route is `/logs`; the trace list is at `/traces`, and a trace opens at `/traces/<trace-id>`. `/chat` redirects to `/logs` for old links. `bin/dev` serves `http://127.0.0.1:3000` and loads `.env.development`, so the app sends its own request, database, and job traces to itself. The UI calls the API at `http://127.0.0.1:3000` directly; the API's default CORS policy allows the development origin. The UI starts a demo session automatically with the public token from `.env.development`; there is no login page.

Development uses the in-app mock agent (`MOCK_AGENT=1`), so the agent chat runs without the private agent service. For development/test, seed the synthetic demo logs once:

```sh
bin/seed-demo-logs
```

The seed writes synthetic logs for development and tests. The live app writes its own logs through the log sink. The seed replaces the demo account's rows, needs `python3`, and never touches production telemetry.

With the app running, you can also seed the trace fixture:

```sh
bin/seed
```

The fixture has about 20 traces across eight services, including slow spans, error spans, SQL, and exceptions. `bin/seed` posts the fixture to the app's ingest endpoint and shifts its start times to the seed time, so the curated traces stay inside the time-range views. It needs `python3` on the development/test host and does not touch the database directly.

`bin/seed` and `bin/seed-demo-logs` are development/test tools. The live demo does not run them; it uses the app's own logs, traces, and the demo driver's 30-second cycles.

## UI

The React app in `web/` is a static single-page app. The chat screen starts a conversation, sends questions to the BFF, and shows the answer, the SQL, and the trace card. The trace screen defaults to the app's own service and lists one row per recent trace, newest first. `Refresh` re-reads the list; the trace detail carries the waterfall and span inspector. Opening a trace shows a summary, the key span, and a waterfall (span bars on one time axis) with a span inspector for SQL, exceptions, and span links. The About page explains the framework boundary, the private agent boundary, and the source. It never carries the ingest token or the internal SQL token; the public demo operator token only starts the shared demo account. A production build writes `web/dist/`:

```sh
cd web
VITE_API_BASE_URL=https://trail-demo-api.snails-rb.org \
VITE_DEMO_OPERATOR_TOKEN=trail-demo-default-token \
npm run build
```

The site origin must be in `TRAIL_CORS_ORIGINS`, and the same public token must be in `TRAIL_OPERATOR_TOKEN`. The run and test commands are in [web/README.md](web/README.md).

## Test

```sh
bin/test
```

The harness runs the native server and drives it over real HTTP. The cases cover the OTLP fixture, auth and body rejections, span storage, the session cookie and JWT, the session-protected trace API, the chat BFF and mock agent, the read-only SQL boundary, the chat-to-SQL trace chain, retention, and the self-tracing filter. The test-only trace capture writes to `tmp/test-traces.jsonl`; it is not part of the production transport.

The web UI gate is separate:

```sh
cd web && npm test
```

It runs Vitest over the chat and trace parsers, formatters, search parameters, and waterfall layout, then Playwright against the real app and Vite. The Playwright run uses the in-app mock agent, seeds its own demo logs and OTLP fixture, and opens the chat answer's trace, so it does not depend on the developer database or the private agent.

## Environment

| Variable | Default | Meaning |
|---|---|---|
| `TRAIL_INGEST_TOKEN` | required for ingest | Bearer token for `POST /v1/traces` and the app's own sender |
| `TRAIL_INTERNAL_SQL_TOKEN` | required for the internal SQL endpoint | Bearer token for `POST /internal/queries`; server-side only |
| `MOCK_AGENT` | `1` in development/test | Use the in-app mock agent; production sets `0` |
| `QUERY_AGENT_URL` | derived from `PORT` when the mock is on | Private query agent base URL for the BFF; server-side only |
| `QUERY_AGENT_OPERATOR_TOKEN` | mock token in development/test | Bearer token for the private agent; server-side only |
| `TRAIL_OPERATOR_TOKEN` | required for session | Public demo token checked by `POST /v1/session`; not the ingest token |
| `SECRET_KEY_BASE` | required for session | Signs the session JWT; server-side only |
| `SESSION_TTL_SECONDS` | `604800` | Session JWT lifetime (7 days) |
| `TRAIL_INGEST_LOOPBACK_ONLY` | off | `1` closes ingest to requests with `X-Forwarded-For` |
| `TRAIL_OTLP_ENDPOINT` | unset (tracing off) | Receiver base URL; the transport appends `/v1/traces` |
| `TRAIL_SAMPLE_RATE` | `1.0` | Share of new traces to record |
| `TRAIL_CORS_ORIGINS` | Vite development origins | Exact browser origins for the demo API; `*` is rejected |
| `DATABASE_PATH` | `storage/development.sqlite3` | SQLite file |
| `HOST_NAME` | `trail-demo` | Host name on the app's own log rows |
| `DEMO_DRIVER` | `1` | Run the demo driver's 30-second workload; test modes and the browser tests set `0` |
| `PORT` | `3000` | HTTP port |

`bin/dev` loads `.env.development` into the development server; that file is local state, copied from [.env.development.example](.env.development.example) and never committed. [.env.example](.env.example) is the same set for Docker Compose; the framework itself does not load `.env` files, and containers do not receive `.env.development`.

The UI build takes `VITE_API_BASE_URL` and `VITE_DEMO_OPERATOR_TOKEN`; the token must match `TRAIL_OPERATOR_TOKEN`. The ingest token, the internal SQL token, the query agent token, and `SECRET_KEY_BASE` never go into the UI bundle.

## Scope

Trail is a demo and a prototype, not a full APM product. It uses one shared ingest token, stores no accounts, and keeps spans and the app's own logs for seven days. The chat analyzes the app's own logs; development/test use a synthetic log seed. The query agent engine is a private service, and development/test use the in-app mock. The session is a signed JWT cookie for the shared demo account; there is no login page and no server-side session store. Protobuf, gzip, nested attributes, tail sampling, and a production UI are out of scope for this backend. The demo UI lives in `web/` and is a static site over the session-protected chat, trace, and log APIs.

## License

MIT. See [LICENSE](LICENSE).
