import { describe, expect, it } from "vitest";

import type { TraceSummary } from "../api/types";
import { traceStory } from "./stories";

function summary(overrides: Partial<TraceSummary> = {}): TraceSummary {
  return {
    traceId: "1".repeat(32),
    service: "trail-demo",
    name: "GET /unknown",
    startUnixNano: "1795946400000000000",
    durationNano: 100_000_000,
    status: "ok",
    spanCount: 3,
    errorCount: 0,
    internal: false,
    ...overrides,
  };
}

describe("trace stories", () => {
  it("names the app's own operations", () => {
    expect(traceStory(summary({ name: "POST /v1/chat/conversations/:id/messages" }))).toContain(
      "sent the question",
    );
    expect(traceStory(summary({ name: "POST /demo/traffic" }))).toContain(
      "queued the count, slow, and failure jobs",
    );
    expect(traceStory(summary({ name: "GET /demo/work" }))).toContain(
      "workload route",
    );
  });

  it("falls back to the operation shape and adds an error sentence", () => {
    expect(traceStory(summary({ name: "GET /checkout/:id" }))).toBe(
      "A request the app traced.",
    );
    expect(
      traceStory(summary({ name: "GET /checkout/:id", errorCount: 2 })),
    ).toBe("A request the app traced. One span reported an error.");
    expect(traceStory(summary({ name: "CustomJob process" }))).toBe(
      "A background job the app traced.",
    );
  });
});
