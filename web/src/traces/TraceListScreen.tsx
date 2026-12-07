import { useInfiniteQuery } from "@tanstack/react-query";
import { Link, useNavigate } from "react-router-dom";

import { fetchTraceList } from "../api/client";
import { traceErrorMessage } from "../api/errors";
import {
  formatCount,
  formatDurationNanoseconds,
  formatUnixNanoWithoutZone,
  isSlowTrace,
} from "../api/format";
import type { TraceSummary } from "../api/types";
import { EmptyState } from "../components/EmptyState";
import { ErrorNotice } from "../components/Notice";
import { StatusBadge } from "../components/StatusBadge";
import { buttonClass } from "../components/buttonStyles";
import { TraceFilterBar } from "./TraceFilterBar";
import {
  defaultTraceFilters,
  hasActiveFilters,
  timeRangeLabels,
  traceListSearchParams,
  type TraceFilters,
} from "./filters";
import { logsPath, traceDetailPath } from "./routes";
import { traceStory } from "./stories";

function TraceRow({ trace }: { trace: TraceSummary }) {
  const slow = isSlowTrace(trace.durationNano);

  return (
    <Link
      data-testid="trace-row"
      data-trace-id={trace.traceId}
      to={traceDetailPath(trace.traceId)}
      state={{ fromList: true }}
      className="block px-3 py-2.5 text-left transition-colors hover:bg-surface-raised"
    >
      <div className="flex flex-wrap items-center gap-2">
        <StatusBadge status={trace.status} />
        {trace.errorCount > 0 && trace.status !== "error" ? (
          <span
            data-testid="child-error-badge"
            title="The root span is not an error; one or more child spans have an error."
            className="rounded-full border border-danger bg-danger-soft px-1.5 py-0.5 text-meta text-danger"
          >
            Child errors
          </span>
        ) : null}
        <span className="min-w-0 max-w-full break-words text-ui font-medium text-ink">
          {trace.name}
        </span>
        <span className="ml-auto flex items-center gap-2">
          <span
            className={`text-ui font-medium ${slow ? "text-warning" : "text-ink"}`}
          >
            {formatDurationNanoseconds(trace.durationNano)}
          </span>
          {slow ? (
            <span className="rounded-full border border-warning bg-warning-soft px-1.5 py-0.5 text-meta text-warning">
              Slow
            </span>
          ) : null}
        </span>
      </div>

      <div className="mt-1 flex flex-wrap items-baseline gap-x-3 gap-y-1 text-meta text-ink-muted">
        <span className="min-w-0 break-words">{traceStory(trace)}</span>
        <span>{trace.service}</span>
        <span>{formatUnixNanoWithoutZone(trace.startUnixNano)}</span>
        <span>{formatCount(trace.spanCount, "span", "spans")}</span>
        {trace.errorCount > 0 ? (
          <span className="text-danger">
            {formatCount(trace.errorCount, "error", "errors")}
          </span>
        ) : null}
        <span className="ml-auto break-all">Trace {trace.traceId}</span>
      </div>
    </Link>
  );
}

type TraceListScreenProps = {
  filters: TraceFilters;
  onFiltersChange: (filters: TraceFilters) => void;
};

export function TraceListScreen({ filters, onFiltersChange }: TraceListScreenProps) {
  const navigate = useNavigate();

  const traces = useInfiniteQuery({
    queryKey: ["traces", filters],
    queryFn: ({ pageParam, signal }) =>
      fetchTraceList(traceListSearchParams(filters, pageParam), signal),
    initialPageParam: null as string | null,
    getNextPageParam: (lastPage) => lastPage.nextCursor,
  });

  const pages = traces.data?.pages ?? [];
  const loaded = pages.flatMap((page) => page.traces);
  const operations = pages[0]?.facets.operations ?? [];
  const filtersActive = hasActiveFilters(filters);
  const rangeLabel = timeRangeLabels[filters.range];

  function resetFilters() {
    onFiltersChange(defaultTraceFilters);
  }

  return (
    <div className="mx-auto flex w-full max-w-[96rem] flex-col gap-4 px-4 py-6">
      <div>
        <h1 className="text-page-title font-semibold text-ink">Traces</h1>
        <p className="mt-1 max-w-3xl text-ui text-ink-muted">
          Trail's internal requests and jobs, recorded by the framework.
        </p>
      </div>

      <TraceFilterBar
        filters={filters}
        operations={operations}
        onFiltersChange={onFiltersChange}
      />

      {traces.isPending ? (
        <div
          className="space-y-3 rounded-lg border border-line bg-surface p-4"
          aria-label="Loading traces"
        >
          {[0, 1, 2, 3, 4].map((row) => (
            <div key={row} className="animate-pulse space-y-2">
              <div className="h-3 w-2/5 rounded bg-surface-raised" />
              <div className="h-2 w-1/4 rounded bg-surface-raised" />
            </div>
          ))}
        </div>
      ) : traces.error !== null && traces.error !== undefined ? (
        <ErrorNotice
          message={traceErrorMessage(traces.error)}
          onRetry={() => void traces.refetch()}
        />
      ) : loaded.length === 0 ? (
        filtersActive ? (
          <EmptyState
            title="No traces match these filters"
            description="Widen the time range or clear a filter."
            action={{ label: "Reset filters", onClick: resetFilters }}
          />
        ) : (
          <EmptyState
            title="No traces in this time range"
            description="Ask the chat a question and open its trace from the answer card."
            action={{ label: "Open the logs", onClick: () => navigate(logsPath) }}
          />
        )
      ) : (
        <div className="space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="text-meta uppercase tracking-wide text-ink-muted">
              Showing {formatCount(loaded.length, "trace", "traces")} · {rangeLabel}
            </span>
            <button
              type="button"
              data-testid="refresh-traces"
              onClick={() => void traces.refetch()}
              disabled={traces.isFetching}
              className={buttonClass("secondary", "compact")}
            >
              {traces.isFetching ? "Refreshing…" : "Refresh"}
            </button>
          </div>

          <div data-testid="trace-list" className="overflow-hidden rounded-lg border border-line bg-surface">
            <ul>
              {loaded.map((trace) => (
                <li key={trace.traceId} className="border-b border-line last:border-b-0">
                  <TraceRow trace={trace} />
                </li>
              ))}
            </ul>
          </div>

          {traces.hasNextPage ? (
            <div className="border-t border-line py-3 text-center">
              <button
                type="button"
                onClick={() => void traces.fetchNextPage()}
                disabled={traces.isFetchingNextPage}
                className={buttonClass("secondary", "compact")}
              >
                {traces.isFetchingNextPage ? "Loading more…" : "Load more"}
              </button>
            </div>
          ) : null}
        </div>
      )}
    </div>
  );
}
