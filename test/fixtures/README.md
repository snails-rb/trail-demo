# Test fixtures

Development, test, and Playwright only. The live demo never reads these files; it writes its own logs and traces.

- `demo_traces.json` — the 20-trace ecommerce fixture posted by `bin/seed` to a local app.
- `otlp_traces_golden.json` — the OTLP contract fixture used by `bin/test`.
