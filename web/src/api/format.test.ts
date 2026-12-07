import { describe, expect, it } from "vitest";

import {
  formatAttributeValue,
  formatCount,
  formatDurationNanoseconds,
  formatOffsetNano,
  formatReceivedAt,
  formatUnixNanoTime,
  formatUnixNanoWithoutZone,
  isSlowTrace,
  parseUnixNano,
} from "./format";

describe("nanosecond values", () => {
  it("parses a decimal nanosecond string exactly", () => {
    expect(parseUnixNano("1764500000123456789")).toBe(1764500000123456789n);
  });

  it("rejects a value outside the contract", () => {
    expect(parseUnixNano("-1")).toBeNull();
    expect(parseUnixNano("1.5")).toBeNull();
    expect(parseUnixNano("not a time")).toBeNull();
    expect(parseUnixNano(null)).toBeNull();
  });

  it("formats the same instant in UTC regardless of the browser zone", () => {
    expect(formatUnixNanoTime("1764500000123000000")).toBe(
      "2025-11-30 10:53:20.123 UTC",
    );
    expect(formatUnixNanoTime(null)).toBe("—");
    expect(formatUnixNanoWithoutZone("1764500000123000000")).toBe(
      "2025-11-30 10:53:20.123",
    );
  });
});

describe("durations", () => {
  it("chooses a legible unit at each scale", () => {
    expect(formatDurationNanoseconds(500)).toBe("500 ns");
    expect(formatDurationNanoseconds(1_000)).toBe("1.00 µs");
    expect(formatDurationNanoseconds(1_000_000)).toBe("1.00 ms");
    expect(formatDurationNanoseconds(6_543_000)).toBe("6.54 ms");
    expect(formatDurationNanoseconds(1_234_000_000)).toBe("1.23 s");
    expect(formatDurationNanoseconds(null)).toBe("—");
    expect(formatDurationNanoseconds("bad")).toBe("—");
  });

  it("adds a sign to an event offset", () => {
    expect(formatOffsetNano(64_000_000n)).toBe("+64.0 ms");
    expect(formatOffsetNano(-2_000n)).toBe("-2.00 µs");
    expect(formatOffsetNano(0n)).toBe("+0 ns");
  });

  it("marks a one-second trace as slow", () => {
    expect(isSlowTrace(999_999_999)).toBe(false);
    expect(isSlowTrace(1_000_000_000)).toBe(true);
    expect(isSlowTrace(null)).toBe(false);
  });
});

describe("display values", () => {
  it("formats counts and scalar attribute values", () => {
    expect(formatCount(1, "span", "spans")).toBe("1 span");
    expect(formatCount(3, "span", "spans")).toBe("3 spans");
    expect(formatAttributeValue(null)).toBe("null");
    expect(formatAttributeValue(true)).toBe("true");
    expect(formatAttributeValue(200)).toBe("200");
    expect(formatAttributeValue("GET")).toBe("GET");
  });

  it("formats the storage time and keeps an unknown value visible", () => {
    expect(formatReceivedAt("2026-11-29T12:13:20.000+00:00")).toBe(
      "2026-11-29 12:13:20.000 UTC",
    );
    expect(formatReceivedAt("not a time")).toBe("not a time");
  });
});
