import { useQuery } from "@tanstack/react-query";
import { useMemo } from "react";
import { Link } from "react-router-dom";

import { fetchTraceDetail } from "../api/client";
import { traceErrorMessage } from "../api/errors";
import { formatCount, formatDurationNanoseconds } from "../api/format";
import { ErrorNotice } from "../components/Notice";
import { Spinner } from "../components/Spinner";
import { traceDetailPath } from "../traces/routes";
import { buildWaterfall, type WaterfallRow } from "../traces/waterfall";

function keyRows(rows: WaterfallRow[]): WaterfallRow[] {
  const root = rows.find((row) => row.depth === 0);
  const key = rows
    .filter(
      (row) =>
        row.depth > 0 &&
        (row.span.name === "query_agent.request" ||
          row.span.name === "internal.query" ||
          row.span.name.startsWith("SELECT")),
    )
    .slice(0, 3);
  return root === undefined ? key : [root, ...key];
}

function barColor(row: WaterfallRow): string {
  if (row.error) {
    return "bg-danger";
  }
  if (row.slow) {
    return "bg-warning";
  }
  return "bg-accent";
}

export function TraceCard({ traceId }: { traceId: string }) {
  // The app delivers its own trace asynchronously; retry the read while the
  // ingest and store catch up instead of showing a 404 flash.
  const trace = useQuery({
    queryKey: ["trace", traceId],
    queryFn: ({ signal }) => fetchTraceDetail(traceId, signal),
    retry: 5,
    retryDelay: 1_000,
  });
  const spans = trace.data?.spans;
  const waterfall = useMemo(
    () => (spans === undefined ? null : buildWaterfall(spans)),
    [spans],
  );

  if (trace.isPending) {
    return (
      <article
        data-testid="chat-trace-card"
        className="mt-3 flex items-center gap-2 rounded-lg border border-line bg-surface-inset p-3 text-ui text-ink-muted"
      >
        <Spinner label="Loading the answer's trace" />
        Loading the answer's trace…
      </article>
    );
  }

  if (trace.isError || waterfall === null) {
    return (
      <article data-testid="chat-trace-card" className="mt-3">
        <ErrorNotice
          message={traceErrorMessage(trace.error)}
          onRetry={() => void trace.refetch()}
        />
      </article>
    );
  }

  const rows = keyRows(waterfall.rows);

  return (
    <article
      data-testid="chat-trace-card"
      className="mt-3 rounded-lg border border-line bg-surface-inset p-3"
    >
      <header className="flex flex-wrap items-baseline gap-2">
        <span className="text-meta uppercase tracking-wide text-ink-muted">
          Analysis trace
        </span>
        <span className="text-meta text-ink-muted">
          {formatCount(waterfall.rows.length, "span", "spans")} ·{" "}
          {formatDurationNanoseconds(waterfall.durationNano)}
        </span>
      </header>

      <ul className="mt-2 space-y-1">
        {rows.map((row) => (
          <li key={row.span.spanId} className="flex items-center gap-2">
            <span className="w-40 shrink-0 truncate text-meta text-ink" title={row.span.name}>
              {row.span.name}
            </span>
            <span className="relative h-3 min-w-0 flex-1 overflow-hidden rounded-sm border border-line timeline-track">
              <span
                aria-hidden
                className={`absolute inset-y-0 rounded-sm ${barColor(row)}`}
                style={{
                  left: `${row.offsetShare * 100}%`,
                  width: `${row.widthShare * 100}%`,
                  minWidth: "2px",
                }}
              />
            </span>
            <span className="w-16 text-right text-meta text-ink-muted">
              {formatDurationNanoseconds(row.durationNano)}
            </span>
          </li>
        ))}
      </ul>

      <Link
        to={traceDetailPath(traceId)}
        data-testid="chat-trace-link"
        className="mt-2 inline-block text-ui text-accent underline-offset-2 hover:underline"
      >
        Open full trace
      </Link>
    </article>
  );
}
