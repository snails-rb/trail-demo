import { describe, expect, it } from "vitest";

import { ApiError } from "./errors";
import { parseTraceDetail, parseTraceListPage } from "./types";

const traceId = "1".repeat(32);

const summary = {
  trace_id: traceId,
  service: "checkout-api",
  name: "GET /checkout/:id",
  start_unix_nano: "1795946400000000000",
  duration_nano: 100_000_000,
  status: "ok",
  span_count: 3,
  error_count: 1,
  internal: false,
};

const span = {
  trace_id: traceId,
  span_id: "2".repeat(16),
  parent_span_id: null,
  service: "checkout-api",
  host: "web-1",
  name: "GET /checkout/:id",
  kind: "server",
  start_unix_nano: "1795946400000000000",
  end_unix_nano: "1795946400100000000",
  duration_nano: 100_000_000,
  status: "ok",
  status_message: null,
  attributes: { "http.route": "/checkout/:id", "http.response.status_code": 200 },
  events: [
    {
      timeUnixNano: 1795946400050000000,
      name: "exception",
      attributes: { "exception.type": "RuntimeError", "exception.message": "boom" },
    },
  ],
  resource: { "service.name": "checkout-api", "host.name": "web-1" },
  links: [
    {
      trace_id: "3".repeat(32),
      span_id: "4".repeat(16),
      attributes: { "link.kind": "job" },
    },
  ],
  received_at: "2026-11-29T10:00:01.000+00:00",
};

describe("trace list", () => {
  it("parses the summary, next cursor, and facets", () => {
    const parsed = parseTraceListPage({
      traces: [summary],
      next_cursor: "next-page",
      facets: { services: ["checkout-api"], operations: ["GET /checkout/:id"] },
    });
    expect(parsed.traces).toHaveLength(1);
    expect(parsed.traces[0]?.traceId).toBe(traceId);
    expect(parsed.traces[0]?.durationNano).toBe(100_000_000);
    expect(parsed.traces[0]?.errorCount).toBe(1);
    expect(parsed.traces[0]?.internal).toBe(false);
    expect(parsed.nextCursor).toBe("next-page");
    expect(parsed.facets.services).toEqual(["checkout-api"]);
    expect(parsed.facets.operations).toEqual(["GET /checkout/:id"]);
  });

  it("accepts a null next cursor", () => {
    const parsed = parseTraceListPage({
      traces: [],
      next_cursor: null,
      facets: { services: [], operations: [] },
    });
    expect(parsed.nextCursor).toBeNull();
  });

  it("fails loudly on a missing list or a wrong id", () => {
    expect(() => parseTraceListPage({})).toThrow(ApiError);
    expect(() =>
      parseTraceListPage({
        traces: [{ ...summary, trace_id: "not-an-id" }],
        next_cursor: null,
        facets: { services: [], operations: [] },
      }),
    ).toThrow(ApiError);
    expect(() =>
      parseTraceListPage({
        traces: [{ ...summary, status: "failed" }],
        next_cursor: null,
        facets: { services: [], operations: [] },
      }),
    ).toThrow(ApiError);
  });
});

describe("trace detail", () => {
  it("parses the documented span shape", () => {
    const parsed = parseTraceDetail({ trace_id: traceId, internal: false, spans: [span] });
    expect(parsed.internal).toBe(false);
    expect(parsed.spans[0]?.spanId).toBe("2".repeat(16));
    expect(parsed.spans[0]?.attributes["http.response.status_code"]).toBe(200);
    expect(parsed.spans[0]?.events[0]?.attributes["exception.type"]).toBe("RuntimeError");
    expect(parsed.spans[0]?.links[0]?.traceId).toBe("3".repeat(32));
    expect(parsed.spans[0]?.links[0]?.attributes["link.kind"]).toBe("job");
  });

  it("rejects nested attributes and foreign spans", () => {
    expect(() =>
      parseTraceDetail({
        trace_id: traceId,
        internal: false,
        spans: [{ ...span, attributes: { nested: { value: 1 } } }],
      }),
    ).toThrow(ApiError);
    expect(() =>
      parseTraceDetail({
        trace_id: traceId,
        internal: false,
        spans: [{ ...span, trace_id: "3".repeat(32) }],
      }),
    ).toThrow(ApiError);
    expect(() =>
      parseTraceDetail({ trace_id: traceId, spans: [span] }),
    ).toThrow(ApiError);
  });
});
