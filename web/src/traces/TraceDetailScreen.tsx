import { useQuery } from "@tanstack/react-query";
import { useMemo, useState } from "react";
import { Link } from "react-router-dom";

import { fetchTraceDetail } from "../api/client";
import { traceErrorMessage } from "../api/errors";
import {
  formatCount,
  formatDurationNanoseconds,
  formatUnixNanoTime,
} from "../api/format";
import { ErrorNotice } from "../components/Notice";
import { Spinner } from "../components/Spinner";
import { StatusBadge } from "../components/StatusBadge";
import { buttonClass } from "../components/buttonStyles";
import { SpanDetail } from "./SpanDetail";
import { TraceWaterfall } from "./TraceWaterfall";
import { logsPath } from "./routes";
import { traceSummaryText } from "./summary";
import { buildWaterfall, initialSpanId } from "./waterfall";

type TraceDetailScreenProps = {
  traceId: string;
  onBack: () => void;
};

export function TraceDetailScreen({ traceId, onBack }: TraceDetailScreenProps) {
  const [selectedSpanId, setSelectedSpanId] = useState<string | null>(null);
  const trace = useQuery({
    queryKey: ["trace", traceId],
    queryFn: ({ signal }) => fetchTraceDetail(traceId, signal),
  });

  const spans = trace.data?.spans;
  const waterfall = useMemo(() => (spans === undefined ? null : buildWaterfall(spans)), [spans]);

  if (trace.isPending) {
    return (
      <div className="mx-auto flex w-full max-w-[96rem] flex-col gap-4 px-4 py-6">
        <div className="flex items-center gap-3 text-body text-ink-muted">
          <Spinner label="Loading trace" />
          Loading trace…
        </div>
      </div>
    );
  }

  if (trace.isError || waterfall === null) {
    return (
      <div className="mx-auto flex w-full max-w-[96rem] flex-col gap-4 px-4 py-6">
        <div>
          <button
            type="button"
            onClick={onBack}
            className={buttonClass("secondary", "compact")}
          >
            ← All traces
          </button>
        </div>
        <ErrorNotice
          message={traceErrorMessage(trace.error)}
          onRetry={() => void trace.refetch()}
        />
        <p className="break-all text-meta text-ink-muted">{traceId}</p>
      </div>
    );
  }

  const root = waterfall.root;
  const internal = trace.data.internal;
  const summary = traceSummaryText(waterfall);
  const errorCount = waterfall.rows.filter((row) => row.error).length;
  const initialId = initialSpanId(waterfall);
  const selectedRow =
    waterfall.rows.find((row) => row.span.spanId === selectedSpanId) ??
    waterfall.rows.find((row) => row.span.spanId === initialId) ??
    waterfall.rows[0];

  return (
    <div className="mx-auto flex w-full max-w-[96rem] flex-col gap-4 px-4 py-6">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <button
          type="button"
          onClick={onBack}
          className={buttonClass("secondary", "compact")}
        >
          ← All traces
        </button>
        <Link
          to={logsPath}
          data-testid="back-to-logs"
          className={buttonClass("secondary", "compact")}
        >
          Logs
        </Link>
      </div>

      <div className="rounded-lg border border-line bg-surface p-4">
        <div className="flex flex-wrap items-center gap-2">
          {root === null ? null : <StatusBadge status={root.status} />}
          {internal ? (
            <span
              data-testid="internal-badge"
              className="rounded-full border border-line-strong bg-surface-raised px-1.5 py-0.5 text-meta text-ink-muted"
            >
              Internal
            </span>
          ) : null}
          <span className="rounded-full border border-line-strong bg-surface-raised px-1.5 py-0.5 text-meta text-ink-muted">
            Trace
          </span>
          {root === null ? null : (
            <span className="text-ui text-ink-muted">{root.service}</span>
          )}
        </div>
        <h1 className="mt-2 break-words text-page-title font-semibold text-ink">
          {root?.name ?? "Trace detail"}
        </h1>
        <p className="mt-1 break-all text-meta text-ink-muted">{traceId}</p>

        <dl className="mt-3 grid grid-cols-2 gap-x-4 gap-y-1 text-ui sm:grid-cols-4">
          <div>
            <dt className="text-meta uppercase tracking-wide text-ink-muted">Start</dt>
            <dd className="text-ink">{formatUnixNanoTime(waterfall.startNano.toString())}</dd>
          </div>
          <div>
            <dt className="text-meta uppercase tracking-wide text-ink-muted">Duration</dt>
            <dd className="text-ink">{formatDurationNanoseconds(waterfall.durationNano)}</dd>
          </div>
          <div>
            <dt className="text-meta uppercase tracking-wide text-ink-muted">Spans</dt>
            <dd className="text-ink">{formatCount(waterfall.rows.length, "span", "spans")}</dd>
          </div>
          <div>
            <dt className="text-meta uppercase tracking-wide text-ink-muted">Errors</dt>
            <dd className={errorCount > 0 ? "text-danger" : "text-ink"}>
              {formatCount(errorCount, "error", "errors")}
            </dd>
          </div>
        </dl>

        <p
          data-testid="trace-summary"
          className="mt-3 max-w-4xl text-body text-ink"
        >
          {summary}
        </p>
        <div
          data-testid="framework-note"
          className="mt-3 rounded-md border border-line bg-surface-inset px-3 py-2 text-ui text-ink-muted"
        >
          <span className="font-medium text-ink">Framework note.</span> snails
          emits the HTTP request, SQL, and job process spans. App spans carry the
          app's own names, such as{" "}
          <code className="text-code text-ink">trail.workload</code> and{" "}
          <code className="text-code text-ink">internal.query</code>.
        </div>
      </div>

      <div className="grid items-start gap-4 lg:grid-cols-[minmax(0,1fr)_26rem]">
        <TraceWaterfall
          waterfall={waterfall}
          selectedSpanId={selectedRow?.span.spanId ?? null}
          onSelectSpan={setSelectedSpanId}
        />
        {selectedRow === undefined ? null : (
          <SpanDetail span={selectedRow.span} traceStartNano={waterfall.startNano} />
        )}
      </div>
    </div>
  );
}
