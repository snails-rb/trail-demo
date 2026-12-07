import { describe, expect, it } from "vitest";

import {
  ApiError,
  chatErrorMessage,
  demoErrorMessage,
  traceErrorMessage,
} from "./errors";

describe("demo API errors", () => {
  it("names the shared demo API for transport and server failures", () => {
    expect(demoErrorMessage(new ApiError(0, ""))).toBe(
      "The demo API is unreachable. Check the connection and try again.",
    );
    expect(demoErrorMessage(new ApiError(500, ""))).toBe(
      "The demo API returned an unexpected response.",
    );
    expect(demoErrorMessage(new ApiError(503, ""))).toBe(
      "The demo API returned an error.",
    );
  });

  it("uses a generic not-found message for shared API screens", () => {
    expect(demoErrorMessage(new ApiError(404, ""))).toBe(
      "The requested item was not found.",
    );
  });

  it("keeps a trace-specific not-found message", () => {
    expect(traceErrorMessage(new ApiError(404, ""))).toBe(
      "The trace was not found.",
    );
    expect(traceErrorMessage(new ApiError(500, ""))).toBe(
      "The demo API returned an unexpected response.",
    );
  });

  it("keeps the chat and agent messages", () => {
    expect(chatErrorMessage(new ApiError(404, ""))).toBe(
      "The conversation was not found.",
    );
    expect(chatErrorMessage(new ApiError(503, ""))).toBe(
      "The query agent is unavailable. Try again in a moment.",
    );
  });
});
