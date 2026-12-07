import { parseUnixNano } from "../api/format";
import type { TraceSpan } from "../api/types";

// A child span is slow when it takes at least a fifth of the trace and is
// long enough to notice. Root rows already cover the trace's main work, so
// they are not marked slow.
export const SLOW_SPAN_MIN_NANO = 1_000_000;
export const SLOW_SPAN_SHARE = 0.2;

export type WaterfallRow = {
  span: TraceSpan;
  depth: number;
  offsetNano: bigint;
  durationNano: number;
  offsetShare: number;
  widthShare: number;
  slow: boolean;
  error: boolean;
};

export type Waterfall = {
  startNano: bigint;
  endNano: bigint;
  durationNano: number;
  rows: WaterfallRow[];
  root: TraceSpan | null;
};

// The span the detail screen selects when it first opens: the first error
// span, otherwise the slowest child when one is marked slow, otherwise the
// root. The slow child is the span that explains why the trace lasted longer
// than its request, such as an agent call that continued after the response.
export function initialSpanId(waterfall: Waterfall): string | null {
  const firstError = waterfall.rows.find((row) => row.error);
  if (firstError !== undefined) {
    return firstError.span.spanId;
  }

  const slowestChild = waterfall.rows
    .filter((row) => row.depth > 0 && row.slow)
    .sort((left, right) => right.durationNano - left.durationNano)[0];
  if (slowestChild !== undefined) {
    return slowestChild.span.spanId;
  }

  if (waterfall.root !== null) {
    return waterfall.root.spanId;
  }
  const firstRow = waterfall.rows[0];
  return firstRow === undefined ? null : firstRow.span.spanId;
}

function parseStartTime(value: string, span: TraceSpan): bigint {
  const parsed = parseUnixNano(value);
  if (parsed === null) {
    throw new Error(`Span ${span.spanId} has an invalid start time.`);
  }
  return parsed;
}

function endOf(span: TraceSpan, start: bigint): bigint {
  if (span.endUnixNano !== null) {
    const parsed = parseUnixNano(span.endUnixNano);
    if (parsed === null) {
      throw new Error(`Span ${span.spanId} has an invalid end time.`);
    }
    return parsed < start ? start : parsed;
  }
  return start + BigInt(Math.max(0, Math.trunc(span.durationNano ?? 0)));
}

function durationOf(span: TraceSpan, start: bigint, end: bigint): number {
  if (span.durationNano !== null) {
    return Math.max(0, span.durationNano);
  }
  return Math.max(0, Number(end - start));
}

function compareByStart(
  left: TraceSpan,
  right: TraceSpan,
  starts: Map<string, bigint>,
): number {
  const leftStart = starts.get(left.spanId) ?? 0n;
  const rightStart = starts.get(right.spanId) ?? 0n;
  if (leftStart !== rightStart) {
    return leftStart < rightStart ? -1 : 1;
  }
  return left.spanId.localeCompare(right.spanId);
}

export function buildWaterfall(spans: TraceSpan[]): Waterfall {
  if (spans.length === 0) {
    return {
      startNano: 0n,
      endNano: 0n,
      durationNano: 0,
      rows: [],
      root: null,
    };
  }

  const byId = new Map<string, TraceSpan>();
  const starts = new Map<string, bigint>();
  const ends = new Map<string, bigint>();
  for (const span of spans) {
    if (byId.has(span.spanId)) {
      throw new Error(`The trace has two spans with id ${span.spanId}.`);
    }
    byId.set(span.spanId, span);
    // Parse the start once here so a malformed time fails before layout.
    const start = parseStartTime(span.startUnixNano, span);
    starts.set(span.spanId, start);
    ends.set(span.spanId, endOf(span, start));
  }

  const parentOf = new Map<string, string | null>();
  for (const span of spans) {
    const candidate = span.parentSpanId;
    parentOf.set(
      span.spanId,
      candidate !== null && candidate !== span.spanId && byId.has(candidate) ? candidate : null,
    );
  }

  // A malformed parent chain must not recurse forever; clear the whole cycle
  // so its members become roots instead of being dropped.
  function clearParentCycle(spanId: string) {
    const chain: string[] = [];
    const seen = new Set<string>();
    let cursor: string | null = spanId;
    while (cursor !== null) {
      if (seen.has(cursor)) {
        for (const id of chain) {
          parentOf.set(id, null);
        }
        return;
      }
      seen.add(cursor);
      chain.push(cursor);
      cursor = parentOf.get(cursor) ?? null;
    }
  }
  for (const span of spans) {
    clearParentCycle(span.spanId);
  }

  const children = new Map<string | null, TraceSpan[]>();
  for (const span of spans) {
    const parent = parentOf.get(span.spanId) ?? null;
    const siblings = children.get(parent);
    if (siblings === undefined) {
      children.set(parent, [span]);
    } else {
      siblings.push(span);
    }
  }
  for (const siblings of children.values()) {
    siblings.sort((left, right) => compareByStart(left, right, starts));
  }

  let startNano: bigint | null = null;
  let endNano: bigint | null = null;
  for (const span of spans) {
    const start = starts.get(span.spanId) ?? 0n;
    const end = ends.get(span.spanId) ?? start;
    if (startNano === null || start < startNano) {
      startNano = start;
    }
    if (endNano === null || end > endNano) {
      endNano = end;
    }
  }
  const traceStart = startNano ?? 0n;
  const traceEnd = endNano ?? traceStart;
  const traceDuration = Math.max(0, Number(traceEnd - traceStart));
  const roots = children.get(null) ?? [];
  const root = roots[0] ?? null;

  const rows: WaterfallRow[] = [];
  const visited = new Set<string>();

  function append(parent: string | null, depth: number) {
    for (const span of children.get(parent) ?? []) {
      if (visited.has(span.spanId)) {
        continue;
      }
      visited.add(span.spanId);
      const start = starts.get(span.spanId) ?? traceStart;
      const end = ends.get(span.spanId) ?? start;
      const duration = durationOf(span, start, end);
      const offset = start > traceStart ? start - traceStart : 0n;
      const offsetShare =
        traceDuration > 0 ? Math.min(1, Number(offset) / traceDuration) : 0;
      const widthShare =
        traceDuration > 0 ? Math.min(1, duration / traceDuration) : 0;
      rows.push({
        span,
        depth,
        offsetNano: offset,
        durationNano: duration,
        offsetShare,
        widthShare,
        slow:
          depth > 0 &&
          duration >= SLOW_SPAN_MIN_NANO &&
          widthShare >= SLOW_SPAN_SHARE,
        error: span.status === "error",
      });
      append(span.spanId, depth + 1);
    }
  }
  append(null, 0);

  return {
    startNano: traceStart,
    endNano: traceEnd,
    durationNano: traceDuration,
    rows,
    root,
  };
}
