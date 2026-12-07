import type { ScalarValue } from "./types";

const nanosecondPattern = /^\d+$/;

export function parseUnixNano(value: string | null | undefined): bigint | null {
  if (value === null || value === undefined || !nanosecondPattern.test(value)) {
    return null;
  }
  try {
    return BigInt(value);
  } catch {
    return null;
  }
}

function formatUnit(value: number): string {
  if (value >= 100) {
    return value.toFixed(0);
  }
  if (value >= 10) {
    return value.toFixed(1);
  }
  return value.toFixed(2);
}

// Durations arrive in nanoseconds; each screen reads a unit that stays legible
// at its scale instead of converting every value by hand.
export function formatDurationNanoseconds(
  value: number | string | null | undefined,
): string {
  if (value === null || value === undefined || value === "") {
    return "—";
  }
  const nano = typeof value === "string" ? Number(value) : value;
  if (!Number.isFinite(nano)) {
    return "—";
  }
  const magnitude = Math.abs(nano);
  if (magnitude < 1_000) {
    return `${Math.round(magnitude)} ns`;
  }
  if (magnitude < 1_000_000) {
    return `${formatUnit(magnitude / 1_000)} µs`;
  }
  if (magnitude < 1_000_000_000) {
    return `${formatUnit(magnitude / 1_000_000)} ms`;
  }
  return `${formatUnit(magnitude / 1_000_000_000)} s`;
}

// The list and detail headers show one UTC spelling so times from different
// hosts read on the same clock.
export function formatUnixNanoTime(value: string | null | undefined): string {
  const nano = parseUnixNano(value);
  if (nano === null) {
    return "—";
  }
  const millis = Number(nano / 1_000_000n);
  const date = new Date(millis);
  if (Number.isNaN(date.getTime())) {
    return "—";
  }
  return date.toISOString().replace("T", " ").replace("Z", " UTC");
}

// The list header already says UTC, so its rows omit the suffix and fit on
// one line.
export function formatUnixNanoWithoutZone(value: string | null | undefined): string {
  return formatUnixNanoTime(value).replace(/ UTC$/, "");
}

export function formatOffsetNano(offset: bigint): string {
  const sign = offset < 0n ? "-" : "+";
  const magnitude = offset < 0n ? -offset : offset;
  return `${sign}${formatDurationNanoseconds(Number(magnitude))}`;
}

export function formatReceivedAt(value: string | null | undefined): string {
  if (value === null || value === undefined || value.length === 0) {
    return "—";
  }
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) {
    return value;
  }
  return date.toISOString().replace("T", " ").replace("Z", " UTC");
}

export function formatCount(count: number, singular: string, plural: string): string {
  return `${count} ${count === 1 ? singular : plural}`;
}

export function formatAttributeValue(value: ScalarValue): string {
  if (value === null) {
    return "null";
  }
  if (typeof value === "boolean") {
    return value ? "true" : "false";
  }
  return String(value);
}

// A trace at or over one second is slow enough to call out in the list.
export function isSlowTrace(durationNano: number | null | undefined): boolean {
  return durationNano !== null && durationNano !== undefined && durationNano >= 1_000_000_000;
}
