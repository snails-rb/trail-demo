// The API throws one error type so the screens can pick a message by status.
// The server's JSON `error` field is kept as a fallback for an unknown status.
export class ApiError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.name = "ApiError";
    this.status = status;
  }
}

export function isApiError(value: unknown): value is ApiError {
  return value instanceof ApiError;
}

// The demo API serves the session, logs, traces, and chat. Name that shared
// boundary for transport and status errors; a screen that knows its resource
// can override the not-found message.
export function demoErrorMessage(error: unknown): string {
  if (!isApiError(error)) {
    return error instanceof Error && error.message.length > 0
      ? error.message
      : "Something went wrong.";
  }

  switch (error.status) {
    case 0:
      return "The demo API is unreachable. Check the connection and try again.";
    case 404:
      return "The requested item was not found.";
    case 500:
      return "The demo API returned an unexpected response.";
    default:
      return error.message.length > 0
        ? error.message
        : "The demo API returned an error.";
  }
}

export function traceErrorMessage(error: unknown): string {
  if (isApiError(error) && error.status === 404) {
    return "The trace was not found.";
  }
  return demoErrorMessage(error);
}

export function chatErrorMessage(error: unknown): string {
  if (!isApiError(error)) {
    return error instanceof Error && error.message.length > 0
      ? error.message
      : "Something went wrong.";
  }

  switch (error.status) {
    case 0:
      return "The chat API is unreachable. Check the connection and try again.";
    case 404:
      return "The conversation was not found.";
    case 502:
    case 503:
    case 504:
      return "The query agent is unavailable. Try again in a moment.";
    case 500:
      return "The chat API returned an unexpected response.";
    default:
      return error.message.length > 0
        ? error.message
        : "The chat API returned an error.";
  }
}
