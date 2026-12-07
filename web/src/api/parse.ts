// Shared response guards. Each API module keeps its own field-level parsers.
import { ApiError } from "./errors";

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

export function record(value: unknown, shape: string): Record<string, unknown> {
  if (!isRecord(value)) {
    throw new ApiError(500, `The API returned an unexpected ${shape}.`);
  }
  return value;
}

export function text(value: unknown, field: string): string {
  if (typeof value !== "string") {
    throw new ApiError(500, `The API response is missing ${field}.`);
  }
  return value;
}

export function optionalText(value: unknown): string | null {
  return typeof value === "string" ? value : null;
}

export function optionalNumber(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}
