import { describe, expect, it } from "vitest";

import { ApiError } from "./errors";
import { parseLogListPage } from "./log-types";

function row(overrides: Record<string, unknown> = {}): Record<string, unknown> {
  return {
    ts: "2026-12-02 07:20:00.123456",
    service: "trail-demo",
    host: "trail-demo",
    pid: 1,
    level: "info",
    event: "request.completed",
    request_id: "abc",
    trace_id: "a".repeat(32),
    span_id: "b".repeat(16),
    message: "POST /traces 202",
    fields: { "url.path": "/traces", "http.response.status_code": 202 },
    ...overrides,
  };
}

describe("parseLogListPage", () => {
  it("parses a log page and keeps nullable ids", () => {
    const page = parseLogListPage({
      logs: [
        row(),
        row({ trace_id: null, span_id: null, request_id: null, pid: null }),
      ],
    });
    expect(page.logs).toHaveLength(2);
    expect(page.logs[0].traceId).toBe("a".repeat(32));
    expect(page.logs[0].fields["http.response.status_code"]).toBe(202);
    expect(page.logs[1].traceId).toBeNull();
    expect(page.logs[1].pid).toBeNull();
  });

  it("rejects a malformed trace id", () => {
    expect(() => parseLogListPage({ logs: [row({ trace_id: "not-a-trace" })] })).toThrow(
      ApiError,
    );
  });

  it("rejects a missing log list", () => {
    expect(() => parseLogListPage({})).toThrow(ApiError);
  });
});
