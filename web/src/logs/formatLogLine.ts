import type { LogRow } from "../api/log-types";
import type { ScalarValue } from "../api/types";

// The log row stores the request id twice: once as its own column and once in
// the field bag. The terminal line shows it once, after the fields.
const hiddenFields = new Set([
  "snails.request_id",
  "service.version",
  "service.revision",
  "deployment.environment.name",
  "snails.log.schema_version",
  "snails.rev",
  "snails.version",
  "snails.format",
  "snails.controller",
  "snails.action",
  "snails.port",
  "snails.queue_adapter",
  "snails.db_adapter",
  "snails.workers",
  "snails.worker_concurrency",
]);

function escapeText(value: string): string {
  return value
    .replace(/\\/g, "\\\\")
    .replace(/\n/g, "\\n")
    .replace(/\r/g, "\\r")
    .replace(/\t/g, "\\t");
}

function formatValue(value: ScalarValue): string {
  if (value === null) {
    return "null";
  }
  if (typeof value === "string") {
    return /[ \t\n\r"\\=]/.test(value) ? JSON.stringify(value) : value;
  }
  return String(value);
}

// The log table stores a naive UTC timestamp down to microseconds. A terminal
// line keeps milliseconds; the full precision adds noise without a reader.
export function formatLogTimestamp(value: string): string {
  const match = /^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\.(\d{1,6})$/.exec(value);
  if (match === null) {
    return value;
  }
  return `${match[1]}.${match[2].slice(0, 3)}`;
}

// The part after the timestamp and level: service, event, message, fields, and
// the request id. The trace id is rendered as a link by the stream, so it stays
// out of this string.
export function formatLogBody(log: LogRow): string {
  const fields = Object.entries(log.fields)
    .filter(([key]) => !hiddenFields.has(key))
    .sort(([left], [right]) => left.localeCompare(right))
    .map(([key, value]) => `${key}=${formatValue(value)}`)
    .join(" ");
  const parts = [log.service, log.event, escapeText(log.message)];
  if (fields.length > 0) {
    parts.push(fields);
  }
  if (log.requestId !== null) {
    parts.push(`request_id=${log.requestId}`);
  }
  return parts.join(" ");
}

export function logRowKey(log: LogRow): string {
  return [
    log.ts,
    log.level,
    log.event,
    log.traceId ?? "",
    log.spanId ?? "",
    log.requestId ?? "",
    log.message,
  ].join("|");
}

// The stream keeps a fixed-size window, so the row count stops growing once the
// window is full. Compare row identities instead of the count.
export function addedLogRowKeys(previous: LogRow[], next: LogRow[]): string[] {
  const previousKeys = new Set(previous.map(logRowKey));
  return next.map(logRowKey).filter((key) => !previousKeys.has(key));
}

// The API returns the newest rows first. The stream appends unseen rows at the
// bottom, then keeps the newest window. Returning the previous array when
// nothing is new avoids a re-render every poll.
export function mergeLogRows(
  previous: LogRow[],
  incoming: LogRow[],
  limit = 100,
): LogRow[] {
  const seen = new Set(previous.map(logRowKey));
  const added = [...incoming].reverse().filter((log) => {
    const key = logRowKey(log);
    if (seen.has(key)) {
      return false;
    }
    seen.add(key);
    return true;
  });
  if (added.length === 0) {
    return previous;
  }
  return [...previous, ...added]
    .sort((left, right) => left.ts.localeCompare(right.ts))
    .slice(-limit);
}
