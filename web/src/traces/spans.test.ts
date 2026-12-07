import { describe, expect, it } from "vitest";

import type { SpanEvent, TraceSpan } from "../api/types";
import { attributeEntries, exceptionOf, sqlOf } from "./spans";

function span(overrides: Partial<TraceSpan> = {}): TraceSpan {
  return {
    traceId: "1".repeat(32),
    spanId: "2".repeat(16),
    parentSpanId: null,
    service: "checkout-api",
    host: "web-1",
    name: "SELECT carts",
    kind: "client",
    startUnixNano: "1795946400000000000",
    endUnixNano: "1795946400010000000",
    durationNano: 10_000_000,
    status: "ok",
    statusMessage: null,
    attributes: {},
    events: [],
    resource: {},
    links: [],
    receivedAt: "2026-11-29T10:00:01.000+00:00",
    ...overrides,
  };
}

function event(overrides: Partial<SpanEvent> = {}): SpanEvent {
  return {
    timeUnixNano: 1795946400005000000,
    name: "exception",
    attributes: {},
    ...overrides,
  };
}

describe("span inspection", () => {
  it("finds the parameterized SQL and prefers it over the summary", () => {
    expect(
      sqlOf(span({ attributes: { "db.query.text": "SELECT * FROM carts WHERE id = ?" } })),
    ).toBe("SELECT * FROM carts WHERE id = ?");
    expect(
      sqlOf(
        span({
          attributes: {
            "db.query.text": "SELECT * FROM carts WHERE id = ?",
            "db.query.summary": "SELECT carts",
          },
        }),
      ),
    ).toBe("SELECT * FROM carts WHERE id = ?");
    expect(sqlOf(span({ attributes: { "db.statement": "SELECT 1" } }))).toBe("SELECT 1");
    expect(sqlOf(span({ attributes: { "db.query.summary": "SELECT trace_spans" } }))).toBe(
      "SELECT trace_spans",
    );
    expect(sqlOf(span({ attributes: { "db.query.text": "   " } }))).toBeNull();
    expect(sqlOf(span())).toBeNull();
  });

  it("reads an exception from the standard event or from exception attributes", () => {
    expect(
      exceptionOf(
        event({
          attributes: {
            "exception.type": "RuntimeError",
            "exception.message": "boom",
            "exception.stacktrace": "line 1",
          },
        }),
      ),
    ).toEqual({ type: "RuntimeError", message: "boom", stacktrace: "line 1" });

    expect(
      exceptionOf(event({ name: "db.conflict", attributes: { "exception.message": "locked" } })),
    ).toEqual({ type: null, message: "locked", stacktrace: null });

    expect(exceptionOf(event({ name: "payment.attempt" }))).toBeNull();
  });

  it("sorts attributes by key", () => {
    expect(
      attributeEntries({ "http.route": "/traces", "db.operation.name": "SELECT" }),
    ).toEqual([
      ["db.operation.name", "SELECT"],
      ["http.route", "/traces"],
    ]);
  });
});
