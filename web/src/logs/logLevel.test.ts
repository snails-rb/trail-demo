import { describe, expect, it } from "vitest";

import { levelClass } from "./logLevel";

describe("levelClass", () => {
  it("maps each log level to its terminal color role", () => {
    expect(levelClass("trace")).toBe("text-log-trace");
    expect(levelClass("debug")).toBe("text-log-debug");
    expect(levelClass("info")).toBe("text-log-info");
    expect(levelClass("warn")).toBe("text-log-warn");
    expect(levelClass("warning")).toBe("text-log-warn");
    expect(levelClass("error")).toBe("text-log-error");
    expect(levelClass("fatal")).toBe("text-log-fatal");
    expect(levelClass("INFO")).toBe("text-log-info");
    expect(levelClass("notice")).toBe("text-ink");
  });
});
