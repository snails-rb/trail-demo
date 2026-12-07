// The browser reads the app's log API. The parser keeps the log panel
// on one row shape; a missing or malformed row fails immediately instead of
// rendering a half-filled log line.
import { ApiError } from "./errors";
import { optionalNumber, optionalText, record, text } from "./parse";
import { spanIdPattern, traceIdPattern, type ScalarBag } from "./types";

export type LogRow = {
  ts: string;
  service: string;
  host: string;
  pid: number | null;
  level: string;
  event: string;
  requestId: string | null;
  traceId: string | null;
  spanId: string | null;
  message: string;
  fields: ScalarBag;
};

export type LogListPage = {
  logs: LogRow[];
};

function optionalTraceId(value: unknown, field: string): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  const parsed = text(value, field);
  if (!traceIdPattern.test(parsed)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function optionalSpanId(value: unknown, field: string): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  const parsed = text(value, field);
  if (!spanIdPattern.test(parsed)) {
    throw new ApiError(500, `The API response has an invalid ${field}.`);
  }
  return parsed;
}

function scalarBag(value: unknown, field: string): ScalarBag {
  const body = record(value, field);
  const bag: ScalarBag = {};
  for (const [key, item] of Object.entries(body)) {
    if (
      item === null ||
      typeof item === "string" ||
      typeof item === "boolean" ||
      (typeof item === "number" && Number.isFinite(item))
    ) {
      bag[key] = item;
      continue;
    }
    throw new ApiError(500, `The API response has an invalid ${field} value.`);
  }
  return bag;
}

function logRow(value: unknown): LogRow {
  const body = record(value, "log row");
  return {
    ts: text(body["ts"], "log ts"),
    service: text(body["service"], "log service"),
    host: text(body["host"], "log host"),
    pid: optionalNumber(body["pid"]),
    level: text(body["level"], "log level"),
    event: text(body["event"], "log event"),
    requestId: optionalText(body["request_id"]),
    traceId: optionalTraceId(body["trace_id"], "log trace id"),
    spanId: optionalSpanId(body["span_id"], "log span id"),
    message: text(body["message"], "log message"),
    fields: scalarBag(body["fields"], "log fields"),
  };
}

export function parseLogListPage(value: unknown): LogListPage {
  const body = record(value, "log list");
  const logs = body["logs"];
  if (!Array.isArray(logs)) {
    throw new ApiError(500, "The API response is missing the log list.");
  }
  return { logs: logs.map(logRow) };
}
