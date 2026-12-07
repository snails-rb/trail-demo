import { buttonClass } from "../components/buttonStyles";
import {
  defaultTraceFilters,
  hasActiveFilters,
  timeRangeLabels,
  type TimeRange,
  type TraceFilters,
} from "./filters";

type TraceFilterBarProps = {
  filters: TraceFilters;
  operations: string[];
  onFiltersChange: (filters: TraceFilters) => void;
};

const RANGE_OPTIONS: TimeRange[] = ["15m", "1h", "24h", "7d"];

export function TraceFilterBar({
  filters,
  operations,
  onFiltersChange,
}: TraceFilterBarProps) {
  function change(patch: Partial<TraceFilters>) {
    onFiltersChange({ ...filters, ...patch });
  }

  return (
    <div className="flex flex-wrap items-end gap-2 rounded-lg border border-line bg-surface p-3">
      <div className="grid min-w-0 flex-1 grid-cols-1 gap-2 sm:grid-cols-3">
        <label className="flex min-w-0 flex-col gap-1" htmlFor="trace-range">
          <span className="text-meta uppercase tracking-wide text-ink-muted">Time range</span>
          <select
            id="trace-range"
            value={filters.range}
            onChange={(event) => change({ range: event.target.value as TimeRange })}
            className="w-full rounded-md border border-line-strong bg-surface-inset px-2 py-1.5 text-ui text-ink focus:border-accent"
          >
            {RANGE_OPTIONS.map((value) => (
              <option key={value} value={value}>
                {timeRangeLabels[value]}
              </option>
            ))}
          </select>
        </label>

        <label className="flex min-w-0 flex-col gap-1" htmlFor="trace-operation">
          <span className="text-meta uppercase tracking-wide text-ink-muted">Operation</span>
          <select
            id="trace-operation"
            value={filters.operation}
            onChange={(event) => change({ operation: event.target.value })}
            className="w-full rounded-md border border-line-strong bg-surface-inset px-2 py-1.5 text-ui text-ink focus:border-accent"
          >
            <option value="">All operations</option>
            {operations.map((operation) => (
              <option key={operation} value={operation}>
                {operation}
              </option>
            ))}
          </select>
        </label>

        <label
          className="flex items-center gap-2 self-end rounded-md border border-line-strong bg-surface-inset px-2 py-1.5 text-ui text-ink"
          htmlFor="trace-errors-only"
        >
          <input
            id="trace-errors-only"
            data-testid="errors-only"
            type="checkbox"
            checked={filters.errorsOnly}
            onChange={(event) => change({ errorsOnly: event.target.checked })}
            className="size-3.5 accent-[var(--color-accent)]"
          />
          Errors only
        </label>
      </div>

      {hasActiveFilters(filters) ? (
        <button
          type="button"
          onClick={() => onFiltersChange(defaultTraceFilters)}
          className={buttonClass("secondary", "control")}
        >
          Clear filters
        </button>
      ) : null}
    </div>
  );
}
