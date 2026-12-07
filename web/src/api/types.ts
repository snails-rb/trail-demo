// The browser reads the app's trace API. These parsers narrow that
// contract to the shapes the screens use; an out-of-contract response fails
// immediately instead of rendering a half-filled trace.
import { ApiError } from "./errors";
import { record, text } from "./parse";

export const traceIdPattern = /^[0-9a-f]{32}$/;
export const spanIdPattern = /^[0-9a-f]{16}$/;

export type TraceStatus = "unset" | "ok" | "error";
export type SpanKind = "internal" | "server" | "client" | "producer" | "consumer";
export type ScalarValue = string | number | boolean | null;
export type ScalarBag = Record<string, ScalarValue>;

export type TraceSummary = {
  traceId: string;
  service: string;
  name: string;
  startUnixNano: string;
  durationNano: number | null;
  status: TraceStatus;
  spanCount: number;
  errorCount: number;
  internal: boolean;
};

export type SpanEvent = {
  timeUnixNano: number;
  name: string;
  attributes: ScalarBag;
};

export type TraceSpanLink = {
  traceId: string;
  spanId: string;
  attributes: ScalarBag;
};

export type TraceSpan = {
  traceId: string;
  spanId: string;
  parentSpanId: string | null;
  service: string;
  host: string;
  name: string;
  kind: SpanKind;
  startUnixNano: string;
  endUnixNano: string | null;
  durationNano: number | null;
  status: TraceStatus;
  statusMessage: string | null;
  attributes: ScalarBag;
  events: SpanEvent[];
  resource: ScalarBag;
  links: TraceSpanLink[];
  receivedAt: string;
};

export type TraceDetail = {
  traceId: string;
  internal: boolean;
  spans: TraceSpan[];
};

export type TraceFacets = {
  services: string[];
  operations: string[];
};

export type TraceListPage = {
  traces: TraceSummary[];
  nextCursor: string | null;
  facets: TraceFacets;
};

const traceStatuses: readonly TraceStatus[] = ["unset", "ok", "error"];
const spanKinds: readonly SpanKind[] = [
  "internal",
  "server",
  "client",
  "producer",
  "consumer",
];
const nanosecondPattern = /^\d+$/;

function nullableText(value: unknown, field: string): string | null {
  if (value === null) {
    return null;
  }
  return text(value, field);
}

function number(value: unknown, field: string): number {
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return value;
}

function nullableNumber(value: unknown, field: string): number | null {
  if (value === null) {
    return null;
  }
  return number(value, field);
}

function nonNegativeNumber(value: unknown, field: string): number {
  const parsed = number(value, field);
  if (parsed < 0) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function nanosecondText(value: unknown, field: string): string {
  const parsed = text(value, field);
  if (!nanosecondPattern.test(parsed)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function nullableNanosecondText(value: unknown, field: string): string | null {
  if (value === null) {
    return null;
  }
  return nanosecondText(value, field);
}

function isTraceStatus(value: unknown): value is TraceStatus {
  return typeof value === "string" && traceStatuses.some((status) => status === value);
}

function isSpanKind(value: unknown): value is SpanKind {
  return typeof value === "string" && spanKinds.some((kind) => kind === value);
}

function scalarValue(value: unknown, field: string): ScalarValue {
  if (
    value === null ||
    typeof value === "string" ||
    typeof value === "boolean" ||
    (typeof value === "number" && Number.isFinite(value))
  ) {
    return value;
  }
  throw new ApiError(500, `The API response has an invalid ${field}.`);
}

function scalarBag(value: unknown, field: string): ScalarBag {
  const body = record(value, field);
  const bag: ScalarBag = {};
  for (const [key, item] of Object.entries(body)) {
    bag[key] = scalarValue(item, `${field} value`);
  }
  return bag;
}

function spanId(value: unknown, field: string): string {
  const parsed = text(value, field);
  if (!spanIdPattern.test(parsed)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function traceId(value: unknown, field: string): string {
  const parsed = text(value, field);
  if (!traceIdPattern.test(parsed)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function traceStatus(value: unknown, field: string): TraceStatus {
  if (!isTraceStatus(value)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return value;
}

function spanKind(value: unknown, field: string): SpanKind {
  if (!isSpanKind(value)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return value;
}

function spanEvent(value: unknown): SpanEvent {
  const body = record(value, "span event");
  return {
    timeUnixNano: nonNegativeNumber(body["timeUnixNano"], "span event time"),
    name: text(body["name"], "span event name"),
    attributes: scalarBag(body["attributes"], "span event attributes"),
  };
}

function span(value: unknown): TraceSpan {
  const body = record(value, "span");
  return {
    traceId: traceId(body["trace_id"], "span trace id"),
    spanId: spanId(body["span_id"], "span id"),
    parentSpanId:
      body["parent_span_id"] === null ? null : spanId(body["parent_span_id"], "parent span id"),
    service: text(body["service"], "span service"),
    host: text(body["host"], "span host"),
    name: text(body["name"], "span name"),
    kind: spanKind(body["kind"], "span kind"),
    startUnixNano: nanosecondText(body["start_unix_nano"], "span start"),
    endUnixNano: nullableNanosecondText(body["end_unix_nano"], "span end"),
    durationNano: nullableNumber(body["duration_nano"], "span duration"),
    status: traceStatus(body["status"], "span status"),
    statusMessage: nullableText(body["status_message"], "span status message"),
    attributes: scalarBag(body["attributes"], "span attributes"),
    events: spanEvents(body["events"]),
    resource: scalarBag(body["resource"], "span resource"),
    links: spanLinks(body["links"]),
    receivedAt: text(body["received_at"], "span received time"),
  };
}

function spanEvents(value: unknown): SpanEvent[] {
  if (!Array.isArray(value)) {
    throw new ApiError(500, "The API response is missing span events.");
  }
  return value.map(spanEvent);
}

function spanLink(value: unknown): TraceSpanLink {
  const body = record(value, "span link");
  return {
    traceId: traceId(body["trace_id"], "link trace id"),
    spanId: spanId(body["span_id"], "link span id"),
    attributes: scalarBag(body["attributes"], "link attributes"),
  };
}

function spanLinks(value: unknown): TraceSpanLink[] {
  if (!Array.isArray(value)) {
    throw new ApiError(500, "The API response is missing span links.");
  }
  return value.map(spanLink);
}

function traceSummary(value: unknown): TraceSummary {
  const body = record(value, "trace summary");
  return {
    traceId: traceId(body["trace_id"], "trace id"),
    service: text(body["service"], "trace service"),
    name: text(body["name"], "trace name"),
    startUnixNano: nanosecondText(body["start_unix_nano"], "trace start"),
    durationNano: nullableNumber(body["duration_nano"], "trace duration"),
    status: traceStatus(body["status"], "trace status"),
    spanCount: nonNegativeNumber(body["span_count"], "trace span count"),
    errorCount: nonNegativeNumber(body["error_count"], "trace error count"),
    internal: boolean(body["internal"], "trace internal flag"),
  };
}

function boolean(value: unknown, field: string): boolean {
  if (typeof value !== "boolean") {
    throw new ApiError(500, `The API response is missing ${field}.`);
  }
  return value;
}

function stringArray(value: unknown, field: string): string[] {
  if (!Array.isArray(value)) {
    throw new ApiError(500, `The API response is missing ${field}.`);
  }
  return value.map((item) => text(item, `${field} entry`));
}

function traceFacets(value: unknown): TraceFacets {
  const body = record(value, "trace facets");
  return {
    services: stringArray(body["services"], "service facets"),
    operations: stringArray(body["operations"], "operation facets"),
  };
}

export function parseTraceListPage(value: unknown): TraceListPage {
  const body = record(value, "trace list");
  const traces = body["traces"];
  if (!Array.isArray(traces)) {
    throw new ApiError(500, "The API response is missing the trace list.");
  }
  return {
    traces: traces.map(traceSummary),
    nextCursor: nullableText(body["next_cursor"], "next cursor"),
    facets: traceFacets(body["facets"]),
  };
}

export function parseTraceDetail(value: unknown): TraceDetail {
  const body = record(value, "trace detail");
  const detailTraceId = traceId(body["trace_id"], "trace id");
  const spans = body["spans"];
  if (!Array.isArray(spans)) {
    throw new ApiError(500, "The API response is missing trace spans.");
  }
  const parsedSpans = spans.map(span);
  if (parsedSpans.some((parsed) => parsed.traceId !== detailTraceId)) {
    throw new ApiError(500, "The API response mixed spans from another trace.");
  }
  return {
    traceId: detailTraceId,
    internal: boolean(body["internal"], "trace internal flag"),
    spans: parsedSpans,
  };
}
