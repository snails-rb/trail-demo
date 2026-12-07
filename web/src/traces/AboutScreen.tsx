import type { ReactNode } from "react";
import { Link } from "react-router-dom";

import { buttonClass } from "../components/buttonStyles";
import { logsPath, traceListPath } from "./routes";

function Section({ title, children }: { title: string; children: ReactNode }) {
  return (
    <section className="border-t border-line pt-6">
      <h2 className="text-heading font-semibold text-ink">{title}</h2>
      <div className="mt-3 space-y-3 text-body text-ink-muted">{children}</div>
    </section>
  );
}

export function AboutScreen() {
  return (
    <div className="mx-auto flex w-full max-w-4xl flex-col gap-6 px-4 py-6">
      <div>
        <h1 className="text-page-title font-semibold text-ink">About Trail</h1>
        <p className="mt-2 text-body text-ink-muted">
          Trail is a public demo for snails, not an APM. It shows a small
          snails app asking a private query agent about its request, job,
          and demo-driver logs, running the generated SQL on a read-only
          connection, and recording the trace of that work. Development and
          browser tests use synthetic fixtures; the live demo generates
          its own logs and traces.
        </p>
      </div>

      <Section title="What runs where">
        <table className="w-full table-fixed border-collapse text-ui">
          <thead>
            <tr className="border-b border-line text-left text-meta uppercase tracking-wide text-ink-muted">
              <th className="w-1/2 py-2 pr-4 font-normal">Framework (snails)</th>
              <th className="w-1/2 py-2 font-normal">This app (Trail)</th>
            </tr>
          </thead>
          <tbody className="align-top">
            <tr className="border-b border-line last:border-b-0">
              <td className="py-2 pr-4 text-ink">
                HTTP server, router, SQLite adapter, job queue, tracer, OTLP
                exporter
              </td>
              <td className="py-2 text-ink">
                Chat BFF, demo logs, read-only SQL boundary, trace store and API,
                session auth, and the React UI
              </td>
            </tr>
          </tbody>
        </table>
        <p>
          The query agent is a third service. Its engine, prompts, and
          credentials are private; this repository contains the app, the BFF, the
          read-only SQL boundary, the mock agent, and the trace viewer. The
          framework does not store traces; this app owns storage, retention, and
          the user interface.
        </p>
      </Section>

      <Section title="How a question becomes a trace">
        <p>
          The log page's chat sends a message to the app's BFF. The BFF
          forwards it to the private query agent; the agent decides which SQL to
          run and calls the app's{" "}
          <code className="text-code text-ink">POST /internal/queries</code>{" "}
          boundary. The app runs the statement on a read-only SQLite connection
          and records the chat request, the agent call, and the SQL execution in
          one trace.
        </p>
        <pre className="overflow-x-auto rounded-md border border-line bg-surface-inset p-3 text-code text-ink">
{`POST /v1/chat/conversations/:id/messages
  -> query_agent.request
    -> POST /internal/queries
      -> SELECT ...`}
        </pre>
        <p>
          The answer links to that trace. Open it and select the{" "}
          <code className="text-code text-ink">internal.query</code> span to see
          the statement, the row count, and the timing. The agent engine itself
          is not in this repository.
        </p>
        <p>
          Every trace's resource attributes carry{" "}
          <code className="text-code text-ink">snails.version</code> and{" "}
          <code className="text-code text-ink">snails.rev</code>. Open a trace
          and read its Resource section to see the values that produced it.
        </p>
      </Section>

      <Section title="Source and manual">
        <p>
          The public source is{" "}
          <a
            className="text-accent underline-offset-2 hover:underline"
            href="https://github.com/snails-rb/trail-demo"
            target="_blank"
            rel="noreferrer"
          >
            snails-rb/trail-demo
          </a>
          . The tracing and authentication chapters describe the framework
          boundaries this demo exercises. The query agent is a private service;
          the public code runs with a mock agent.
        </p>
        <ul className="list-disc space-y-1 pl-5">
          <li>
            <a
              className="text-accent underline-offset-2 hover:underline"
              href="https://snails-rb.org/manual/tracing/"
              target="_blank"
              rel="noreferrer"
            >
              Tracing manual
            </a>
          </li>
          <li>
            <a
              className="text-accent underline-offset-2 hover:underline"
              href="https://snails-rb.org/manual/authentication/"
              target="_blank"
              rel="noreferrer"
            >
              Authentication manual
            </a>
          </li>
        </ul>
        <div className="flex flex-wrap gap-2">
          <Link to={logsPath} className={buttonClass("primary", "compact")}>
            Open the logs
          </Link>
          <Link to={traceListPath} className={buttonClass("secondary", "compact")}>
            Open the trace list
          </Link>
        </div>
      </Section>

      <Section title="Run it locally">
        <p>
          The app is a native binary with a SQLite store. The React UI is a
          separate static app. Development uses the in-app mock agent, so the
          agent chat runs without the private agent service.
        </p>
        <pre className="overflow-x-auto rounded-md border border-line bg-surface-inset p-3 text-code text-ink">
{`bin/dev                 # app on http://127.0.0.1:3000
bin/seed-demo-logs      # synthetic logs for the chat
cd web && npm run dev   # UI on http://127.0.0.1:5173

bin/test                # app gate
cd web && npm test      # UI gate`}
        </pre>
      </Section>

      <Section title="What this demo does not do">
        <p>
          It does not receive or store production telemetry data. It has no user
          accounts, real ingest, metrics, probes, paid features, or APM surface
          such as logs correlation, a service map, or trace comparison. It keeps
          spans for seven days, and the waterfall scrolls horizontally on narrow
          screens.
        </p>
      </Section>
    </div>
  );
}
