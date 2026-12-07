import { describe, expect, it } from "vitest";

import type { TraceSpan } from "../api/types";
import { buildWaterfall, initialSpanId } from "./waterfall";

const base = 1_795_946_400_000_000_000n;
const traceId = "1".repeat(32);

function nano(offsetMilliseconds: number): string {
  return (base + BigInt(offsetMilliseconds) * 1_000_000n).toString();
}

let nextSpan = 1;

function span(overrides: Partial<TraceSpan> = {}): TraceSpan {
  const spanId = overrides.spanId ?? (nextSpan++).toString(16).padStart(16, "0");
  return {
    traceId,
    spanId,
    parentSpanId: null,
    service: "checkout-api",
    host: "web-1",
    name: `span-${spanId}`,
    kind: "internal",
    startUnixNano: nano(0),
    endUnixNano: nano(10),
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

describe("waterfall layout", () => {
  it("orders parents before children and indents the tree", () => {
    nextSpan = 1;
    const root = span({ spanId: "a".repeat(16), startUnixNano: nano(0), endUnixNano: nano(100), durationNano: 100_000_000 });
    const earlyChild = span({
      spanId: "b".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(10),
      endUnixNano: nano(20),
      durationNano: 10_000_000,
    });
    const grandchild = span({
      spanId: "c".repeat(16),
      parentSpanId: earlyChild.spanId,
      startUnixNano: nano(12),
      endUnixNano: nano(14),
      durationNano: 2_000_000,
    });
    const lateChild = span({
      spanId: "d".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(30),
      endUnixNano: nano(40),
      durationNano: 10_000_000,
    });

    const waterfall = buildWaterfall([lateChild, earlyChild, grandchild, root]);

    expect(waterfall.root?.spanId).toBe(root.spanId);
    expect(waterfall.durationNano).toBe(100_000_000);
    expect(waterfall.rows.map((row) => [row.span.spanId.slice(0, 1), row.depth])).toEqual([
      ["a", 0],
      ["b", 1],
      ["c", 2],
      ["d", 1],
    ]);
    expect(waterfall.rows[1]?.offsetNano).toBe(10_000_000n);
    expect(waterfall.rows[1]?.offsetShare).toBeCloseTo(0.1);
    expect(waterfall.rows[1]?.widthShare).toBeCloseTo(0.1);
  });

  it("keeps a child with a missing parent visible at the root", () => {
    nextSpan = 1;
    const orphan = span({
      spanId: "e".repeat(16),
      parentSpanId: "f".repeat(16),
      durationNano: 5_000_000,
      endUnixNano: nano(5),
    });

    const waterfall = buildWaterfall([orphan]);

    expect(waterfall.rows).toHaveLength(1);
    expect(waterfall.rows[0]?.depth).toBe(0);
    expect(waterfall.root?.spanId).toBe(orphan.spanId);
  });

  it("marks a child that takes a large share as slow and an error span as error", () => {
    nextSpan = 1;
    const root = span({
      spanId: "1".repeat(16),
      startUnixNano: nano(0),
      endUnixNano: nano(100),
      durationNano: 100_000_000,
    });
    const slow = span({
      spanId: "2".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(10),
      endUnixNano: nano(70),
      durationNano: 60_000_000,
      status: "error",
    });
    const quick = span({
      spanId: "3".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(72),
      endUnixNano: nano(77),
      durationNano: 5_000_000,
    });

    const waterfall = buildWaterfall([root, slow, quick]);

    expect(waterfall.rows[0]?.slow).toBe(false);
    expect(waterfall.rows[0]?.error).toBe(false);
    expect(waterfall.rows[1]?.slow).toBe(true);
    expect(waterfall.rows[1]?.error).toBe(true);
    expect(waterfall.rows[2]?.slow).toBe(false);
  });

  it("selects the first error span initially, or the root when there is no error", () => {
    nextSpan = 1;
    const root = span({
      spanId: "8".repeat(16),
      startUnixNano: nano(0),
      endUnixNano: nano(10),
    });
    const errorChild = span({
      spanId: "9".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(1),
      endUnixNano: nano(5),
      status: "error",
    });

    expect(initialSpanId(buildWaterfall([root, errorChild]))).toBe(errorChild.spanId);
    expect(initialSpanId(buildWaterfall([root]))).toBe(root.spanId);
  });

  it("selects the slow child when the trace continued past the root", () => {
    nextSpan = 1;
    const root = span({
      spanId: "a".repeat(16),
      startUnixNano: nano(0),
      endUnixNano: nano(10),
      durationNano: 10_000_000,
    });
    const agent = span({
      spanId: "b".repeat(16),
      parentSpanId: root.spanId,
      startUnixNano: nano(0),
      endUnixNano: nano(900),
      durationNano: 900_000_000,
    });

    expect(initialSpanId(buildWaterfall([root, agent]))).toBe(agent.spanId);
  });

  it("does not divide by zero when every span has zero duration", () => {
    nextSpan = 1;
    const only = span({
      spanId: "4".repeat(16),
      startUnixNano: nano(0),
      endUnixNano: nano(0),
      durationNano: 0,
    });

    const waterfall = buildWaterfall([only]);

    expect(waterfall.durationNano).toBe(0);
    expect(waterfall.rows[0]?.offsetShare).toBe(0);
    expect(waterfall.rows[0]?.widthShare).toBe(0);
  });

  it("breaks a parent cycle instead of recursing forever", () => {
    nextSpan = 1;
    const left = span({
      spanId: "5".repeat(16),
      parentSpanId: "6".repeat(16),
      startUnixNano: nano(0),
      endUnixNano: nano(10),
    });
    const right = span({
      spanId: "6".repeat(16),
      parentSpanId: "5".repeat(16),
      startUnixNano: nano(1),
      endUnixNano: nano(9),
    });

    const waterfall = buildWaterfall([left, right]);

    expect(waterfall.rows).toHaveLength(2);
    expect(waterfall.rows.every((row) => row.depth === 0)).toBe(true);
  });

  it("rejects two spans with the same id", () => {
    nextSpan = 1;
    const duplicate = span({ spanId: "7".repeat(16) });

    expect(() => buildWaterfall([duplicate, duplicate])).toThrow(/two spans/);
  });
});
