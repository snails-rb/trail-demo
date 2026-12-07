import { defineConfig } from "vitest/config";

// Pure functions only — browser behaviour is covered by Playwright.
export default defineConfig({
  test: {
    environment: "node",
    include: ["src/**/*.test.ts"],
  },
});
