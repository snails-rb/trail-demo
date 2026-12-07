import { describe, expect, it } from "vitest";

import type { TraceSpan } from "../api/types";
import { buildWaterfall } from "./waterfall";
import { traceSummaryText } from "./summary";

const base = 1_795_946_400_000_000_000n;
const traceId = "1".repeat(32);

function nano(offsetMilliseconds: number): string {
  return (base + BigInt(Math.round(offsetMilliseconds * 1_000_000))).toString();
}

function span(overrides: Partial<TraceSpan> = {}): TraceSpan {
  return {
    traceId,
    spanId: "1".repeat(16),
    parentSpanId: null,
    service: "trail-demo",
    host: "trail-demo",
    name: "POST /v1/chat/conversations/:id/messages",
    kind: "server",
    startUnixNano: nano(0),
    endUnixNano: nano(9.26),
    durationNano: 9_260_000,
    status: "ok",
    statusMessage: null,
    attributes: {},
    events: [],
    resource: {},
    links: [],
    receivedAt: "2026-12-02T00:00:00.000+00:00",
    ...overrides,
  };
}

describe("trace summary", () => {
  it("explains a request that answered before the agent finished", () => {
    const root = span();
    const agent = span({
      spanId: "2".repeat(16),
      parentSpanId: root.spanId,
      name: "query_agent.request",
      startUnixNano: nano(0.2),
      endUnixNano: nano(6_660),
      durationNano: 6_659_800_000,
      status: "ok",
    });

    expect(traceSummaryText(buildWaterfall([root, agent]))).toBe(
      "POST /v1/chat/conversations/:id/messages answered in 9.26 ms; the trace lasted 6.66 s because the agent's work continued after the response.",
    );
  });

  it("names the root span for an ordinary trace", () => {
    const root = span({
      name: "GET /up",
      endUnixNano: nano(2),
      durationNano: 2_000_000,
    });

    expect(traceSummaryText(buildWaterfall([root]))).toBe(
      "The root span handled the trace in 2.00 ms over 1 span.",
    );
  });

  it("adds the error sentence", () => {
    const root = span();
    const failed = span({
      spanId: "3".repeat(16),
      parentSpanId: root.spanId,
      name: "DemoFailureJob process",
      startUnixNano: nano(1),
      endUnixNano: nano(2),
      durationNano: 1_000_000,
      status: "error",
    });

    expect(traceSummaryText(buildWaterfall([root, failed]))).toContain(
      "1 span reported an error; the first error is selected below.",
    );
  });
});
