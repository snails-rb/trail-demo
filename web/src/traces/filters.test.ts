import { describe, expect, it } from "vitest";

import {
  defaultTraceFilters,
  hasActiveFilters,
  timeRangeLabels,
  traceListSearchParams,
} from "./filters";

describe("trace search filters", () => {
  it("sends the default range, the app service, and the page size", () => {
    const search = traceListSearchParams(defaultTraceFilters, null);
    expect(search.get("range")).toBe("24h");
    expect(search.get("service")).toBe("trail-demo");
    expect(search.get("limit")).toBe("50");
    expect(search.get("operation")).toBeNull();
    expect(search.get("error_scope")).toBeNull();
    expect(search.get("cursor")).toBeNull();
  });

  it("sends the operation, the errors-only scope, and the next cursor", () => {
    const search = traceListSearchParams(
      {
        range: "1h",
        operation: "GET /checkout/:id",
        errorsOnly: true,
      },
      "next-page",
    );
    expect(search.get("range")).toBe("1h");
    expect(search.get("service")).toBe("trail-demo");
    expect(search.get("operation")).toBe("GET /checkout/:id");
    expect(search.get("error_scope")).toBe("any");
    expect(search.get("limit")).toBe("50");
    expect(search.get("cursor")).toBe("next-page");
  });

  it("reports whether a filter differs from the default", () => {
    expect(hasActiveFilters(defaultTraceFilters)).toBe(false);
    expect(hasActiveFilters({ ...defaultTraceFilters, range: "1h" })).toBe(true);
    expect(
      hasActiveFilters({ ...defaultTraceFilters, operation: "GET /checkout/:id" }),
    ).toBe(true);
    expect(hasActiveFilters({ ...defaultTraceFilters, errorsOnly: true })).toBe(true);
  });

  it("labels the time range presets", () => {
    expect(timeRangeLabels["15m"]).toBe("Last 15 minutes");
    expect(timeRangeLabels["24h"]).toBe("Last 24 hours");
  });
});
