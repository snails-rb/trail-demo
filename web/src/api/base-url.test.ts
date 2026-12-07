import { describe, expect, it } from "vitest";

import { resolveApiBaseUrl } from "./base-url";

describe("API origin", () => {
  it("uses the configured origin and trims a trailing slash", () => {
    expect(resolveApiBaseUrl("https://api.example.com/", "trail.example.com")).toBe(
      "https://api.example.com",
    );
  });

  it("falls back to the local app for local development and preview", () => {
    expect(resolveApiBaseUrl("", "127.0.0.1")).toBe("http://127.0.0.1:3000");
    expect(resolveApiBaseUrl(undefined, "localhost")).toBe("http://127.0.0.1:3000");
  });

  it("fails loudly when a production build has no API origin", () => {
    expect(() => resolveApiBaseUrl("", "trail.example.com")).toThrow(
      /VITE_API_BASE_URL/,
    );
  });
});
