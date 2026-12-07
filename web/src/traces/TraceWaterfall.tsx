import {
  formatDurationNanoseconds,
  formatOffsetNano,
} from "../api/format";
import { StatusBadge } from "../components/StatusBadge";
import type { Waterfall, WaterfallRow } from "./waterfall";

const gridColumns =
  "grid-cols-[minmax(15rem,1.4fr)_minmax(18rem,2fr)_7rem]";

function rowBarColor(row: WaterfallRow): string {
  if (row.error) {
    return "bg-danger";
  }
  if (row.slow) {
    return "bg-warning";
  }
  return "bg-accent";
}

function TimelineAxis({ durationNano }: { durationNano: number }) {
  const ticks = [0, 0.25, 0.5, 0.75, 1];
  return (
    <div className="relative h-4" aria-hidden>
      {ticks.map((tick) => {
        const position = tick * 100;
        const shift = tick === 0 ? "0" : tick === 1 ? "-100%" : "-50%";
        return (
          <span
            key={tick}
            className="absolute top-0 whitespace-nowrap text-meta normal-case text-ink-muted"
            style={{ left: `${position}%`, transform: `translateX(${shift})` }}
          >
            {formatDurationNanoseconds(durationNano * tick)}
          </span>
        );
      })}
    </div>
  );
}

export function TraceWaterfall({
  waterfall,
  selectedSpanId,
  onSelectSpan,
}: {
  waterfall: Waterfall;
  selectedSpanId: string | null;
  onSelectSpan: (spanId: string) => void;
}) {
  return (
    <section
      data-testid="waterfall"
      className="overflow-hidden rounded-lg border border-line bg-surface"
    >
      <div className="flex flex-wrap items-start justify-between gap-3 border-b border-line px-4 py-3">
        <div>
          <h2 className="text-heading font-semibold text-ink">Waterfall</h2>
          <p className="mt-1 text-ui text-ink-muted">
            {waterfall.rows.length} spans over{" "}
            {formatDurationNanoseconds(waterfall.durationNano)}. Select a row to inspect it.
          </p>
        </div>
        <div className="flex flex-wrap items-center gap-3 text-meta text-ink-muted">
          <span className="flex items-center gap-1.5">
            <span aria-hidden className="size-2.5 rounded-sm bg-accent" />
            Span
          </span>
          <span className="flex items-center gap-1.5">
            <span aria-hidden className="size-2.5 rounded-sm bg-warning" />
            Slow
          </span>
          <span className="flex items-center gap-1.5">
            <span aria-hidden className="size-2.5 rounded-sm bg-danger" />
            Error
          </span>
        </div>
      </div>

      <div className="overflow-x-auto">
        <div className="min-w-[52rem]">
          <div
            className={`grid ${gridColumns} gap-3 border-b border-line bg-surface-raised px-3 py-2 text-meta uppercase tracking-wide text-ink-muted`}
          >
            <span>Span</span>
            <span>
              <span className="sr-only">Timeline from zero to the trace duration</span>
              <TimelineAxis durationNano={waterfall.durationNano} />
            </span>
            <span className="text-right">Duration</span>
          </div>

          {waterfall.rows.length === 0 ? (
            <p className="px-4 py-6 text-ui text-ink-muted">This trace has no spans.</p>
          ) : (
            <ul>
              {waterfall.rows.map((row) => {
                const selected = row.span.spanId === selectedSpanId;
                return (
                  <li key={row.span.spanId}>
                    <button
                      type="button"
                      data-testid="span-row"
                      data-span-id={row.span.spanId}
                      aria-pressed={selected}
                      onClick={() => onSelectSpan(row.span.spanId)}
                      title={`${row.span.name} · starts ${formatOffsetNano(row.offsetNano)} · ${formatDurationNanoseconds(row.durationNano)}`}
                      className={`grid w-full ${gridColumns} items-center gap-3 border-b border-line px-3 py-2 text-left transition-colors last:border-b-0 ${
                        selected ? "bg-accent-soft" : "hover:bg-surface-raised"
                      }`}
                    >
                      <span
                        className="min-w-0"
                        style={{ paddingLeft: `${row.depth * 0.875}rem` }}
                      >
                        <span className="flex min-w-0 items-center gap-2">
                          {row.depth > 0 ? (
                            <span aria-hidden className="text-meta text-ink-muted">
                              ↳
                            </span>
                          ) : null}
                          <span className="truncate text-ui font-medium text-ink">
                            {row.span.name}
                          </span>
                          {row.error ? (
                            <StatusBadge status="error" testId="span-status" />
                          ) : null}
                          {row.slow ? (
                            <span
                              data-testid="span-slow-badge"
                              className="rounded-full border border-warning bg-warning-soft px-1.5 py-0.5 text-meta text-warning"
                            >
                              Slow
                            </span>
                          ) : null}
                        </span>
                        <span className="mt-0.5 block truncate text-meta text-ink-muted">
                          {row.span.kind} · {row.span.service}
                        </span>
                      </span>

                      <span className="relative h-5 overflow-hidden rounded-sm border border-line bg-surface-inset timeline-track">
                        <span
                          aria-hidden
                          className={`absolute inset-y-0 rounded-sm ${rowBarColor(row)}`}
                          style={{
                            left: `${row.offsetShare * 100}%`,
                            width: `${row.widthShare * 100}%`,
                            minWidth: "2px",
                          }}
                        />
                      </span>

                      <span
                        className={`text-right text-ui font-medium ${
                          row.error
                            ? "text-danger"
                            : row.slow
                              ? "text-warning"
                              : "text-ink"
                        }`}
                      >
                        {formatDurationNanoseconds(row.durationNano)}
                      </span>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </div>
      </div>
    </section>
  );
}
