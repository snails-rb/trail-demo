import { describe, expect, it } from "vitest";

import type { LogRow } from "../api/log-types";
import {
  addedLogRowKeys,
  formatLogBody,
  formatLogTimestamp,
  logRowKey,
  mergeLogRows,
} from "./formatLogLine";

function log(overrides: Partial<LogRow> = {}): LogRow {
  return {
    ts: "2026-12-02 12:34:56.123456",
    service: "trail-demo",
    host: "trail-demo",
    pid: 1,
    level: "info",
    event: "request.completed",
    requestId: "req-1",
    traceId: "a".repeat(32),
    spanId: "b".repeat(16),
    message: "GET /v1/search -> 200",
    fields: {
      "http.request.method": "GET",
      "url.path": "/v1/search",
      "http.response.status_code": 200,
      "snails.duration_ms": 12,
      "snails.request_id": "req-1",
    },
    ...overrides,
  };
}

describe("log line formatting", () => {
  it("formats the timestamp down to milliseconds", () => {
    expect(formatLogTimestamp(log().ts)).toBe("2026-12-02 12:34:56.123");
  });

  it("shows service, event, message, fields, and the request id once", () => {
    const body = formatLogBody(log());

    expect(body).toContain("trail-demo request.completed");
    expect(body).toContain("GET /v1/search -> 200");
    expect(body).toContain("http.request.method=GET");
    expect(body).toContain("url.path=/v1/search");
    expect(body).toContain("snails.duration_ms=12");
    expect(body).toContain("request_id=req-1");
    expect(body).not.toContain("snails.request_id=");
    expect(body).not.toContain("trace_id=");
  });

  it("quotes field values with spaces and escapes message newlines", () => {
    const body = formatLogBody(
      log({
        message: "first line\nsecond line",
        fields: { "exception.message": "bad input" },
      }),
    );

    expect(body).toContain("first line\\nsecond line");
    expect(body).toContain('exception.message="bad input"');
  });
});

describe("mergeLogRows", () => {
  it("appends unseen rows in time order and keeps the newest window", () => {
    const older = log({ ts: "2026-12-02 12:00:00.000000", message: "older" });
    const newer = log({ ts: "2026-12-02 12:01:00.000000", message: "newer" });
    const latest = log({ ts: "2026-12-02 12:02:00.000000", message: "latest" });

    const first = mergeLogRows([], [newer, older], 2);
    expect(first.map((row) => row.message)).toEqual(["older", "newer"]);

    const second = mergeLogRows(first, [latest, newer, older], 2);
    expect(second.map((row) => row.message)).toEqual(["newer", "latest"]);
  });

  it("returns the previous array when the poll has no new rows", () => {
    const rows = [log()];
    expect(mergeLogRows(rows, [rows[0]], 10)).toBe(rows);
  });
});

describe("addedLogRowKeys", () => {
  it("finds a new row after the fixed window is full", () => {
    const previous = Array.from({ length: 100 }, (_, index) => {
      const minutes = Math.floor(index / 60);
      const seconds = index % 60;
      const ts = `2026-12-02 12:${String(minutes).padStart(2, "0")}:${String(seconds).padStart(2, "0")}.000000`;
      return log({ ts, message: `row-${index}` });
    });
    const added = log({ ts: "2026-12-02 12:02:00.000000", message: "new row" });
    const next = mergeLogRows(previous, [added], 100);

    expect(next).toHaveLength(previous.length);
    expect(addedLogRowKeys(previous, next)).toEqual([logRowKey(added)]);
  });
});
