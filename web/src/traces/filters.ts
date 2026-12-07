export type TimeRange = "15m" | "1h" | "24h" | "7d";

export type TraceFilters = {
  range: TimeRange;
  operation: string;
  errorsOnly: boolean;
};

// The list is always scoped to the app's own service, so a fixture service or
// another app's rows do not fill the first screen.
const APP_SERVICE = "trail-demo";

export const defaultTraceFilters: TraceFilters = {
  range: "24h",
  operation: "",
  errorsOnly: false,
};

export const timeRangeLabels: Record<TimeRange, string> = {
  "15m": "Last 15 minutes",
  "1h": "Last hour",
  "24h": "Last 24 hours",
  "7d": "Last 7 days",
};

const TRACE_LIST_PAGE_SIZE = 50;

// The server applies the filters; the UI sends only the values that differ
// from the default. The page size is part of the API contract, so the list and
// the next cursor share one page size.
export function traceListSearchParams(
  filters: TraceFilters,
  cursor: string | null,
): URLSearchParams {
  const search = new URLSearchParams();
  search.set("range", filters.range);
  search.set("service", APP_SERVICE);
  if (filters.operation.length > 0) {
    search.set("operation", filters.operation);
  }
  if (filters.errorsOnly) {
    search.set("error_scope", "any");
  }
  search.set("limit", String(TRACE_LIST_PAGE_SIZE));
  if (cursor !== null) {
    search.set("cursor", cursor);
  }
  return search;
}

export function hasActiveFilters(filters: TraceFilters): boolean {
  return (
    filters.range !== defaultTraceFilters.range ||
    filters.operation.length > 0 ||
    filters.errorsOnly
  );
}
