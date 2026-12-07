import { ApiError } from "./errors";
import { resolveApiBaseUrl } from "./base-url";
import {
  parseChatAccepted,
  parseChatConversation,
  parseChatConversationSummary,
  type ChatAccepted,
  type ChatConversation,
  type ChatConversationSummary,
} from "./chat-types";
import { parseLogListPage, type LogListPage } from "./log-types";
import {
  parseTraceDetail,
  parseTraceListPage,
  type TraceDetail,
  type TraceListPage,
} from "./types";

const API_BASE_URL = resolveApiBaseUrl(
  import.meta.env.VITE_API_BASE_URL,
  window.location.hostname,
);

// The public demo operator token. It is not a secret; it only starts the
// shared demo session. The session JWT itself stays in an HttpOnly cookie.
const DEMO_OPERATOR_TOKEN =
  import.meta.env.VITE_DEMO_OPERATOR_TOKEN ?? "trail-demo-default-token";

type RequestOptions = {
  method?: string;
  signal?: AbortSignal;
  body?: string;
  headers?: Record<string, string>;
};

export type SessionStatus = {
  authenticated: boolean;
  expiresAt: number | null;
};

async function request(path: string, options: RequestOptions = {}): Promise<unknown> {
  let response: Response;
  try {
    response = await fetch(API_BASE_URL + path, {
      method: options.method ?? "GET",
      headers: {
        Accept: "application/json",
        ...(options.headers ?? {}),
      },
      body: options.body,
      signal: options.signal,
      // The demo API is session-protected. The browser sends the HttpOnly
      // session cookie; JavaScript never reads it.
      credentials: "include",
    });
  } catch (error) {
    if (error instanceof DOMException && error.name === "AbortError") {
      throw error;
    }
    throw new ApiError(0, "The demo API is unreachable.");
  }

  if (response.status === 204) {
    return undefined;
  }

  const responseText = await response.text();
  let body: unknown = {};
  if (responseText.length > 0) {
    try {
      body = JSON.parse(responseText);
    } catch {
      throw new ApiError(500, "The demo API returned an invalid response.");
    }
  }

  if (!response.ok) {
    const message =
      typeof body === "object" &&
      body !== null &&
      "error" in body &&
      typeof body.error === "string"
        ? body.error
        : `HTTP ${response.status}`;
    throw new ApiError(response.status, message);
  }

  return body;
}

function parseSessionStatus(value: unknown): SessionStatus {
  if (typeof value !== "object" || value === null) {
    throw new ApiError(500, "The session API returned an invalid response.");
  }
  const record = value as Record<string, unknown>;
  const authenticated = record["authenticated"];
  const expiresAt = record["expires_at"];
  if (typeof authenticated !== "boolean") {
    throw new ApiError(500, "The session API returned an invalid response.");
  }
  if (expiresAt !== undefined && !(typeof expiresAt === "number" && Number.isInteger(expiresAt))) {
    throw new ApiError(500, "The session API returned an invalid response.");
  }
  return {
    authenticated,
    expiresAt: typeof expiresAt === "number" ? expiresAt : null,
  };
}

export async function fetchSession(): Promise<SessionStatus> {
  return parseSessionStatus(await request("/v1/session"));
}

export async function createSession(): Promise<SessionStatus> {
  return parseSessionStatus(
    await request("/v1/session", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ operator_token: DEMO_OPERATOR_TOKEN }),
    }),
  );
}

export async function ensureSession(): Promise<SessionStatus> {
  const current = await fetchSession();
  if (current.authenticated) {
    return current;
  }
  return createSession();
}

export async function fetchLogs(
  limit: number,
  signal?: AbortSignal,
): Promise<LogListPage> {
  const search = new URLSearchParams({ limit: String(limit) });
  return parseLogListPage(await request(`/logs?${search.toString()}`, { signal }));
}

export async function fetchTraceList(
  search: URLSearchParams,
  signal?: AbortSignal,
): Promise<TraceListPage> {
  return parseTraceListPage(await request(`/traces?${search.toString()}`, { signal }));
}

export async function fetchTraceDetail(
  traceId: string,
  signal?: AbortSignal,
): Promise<TraceDetail> {
  return parseTraceDetail(
    await request(`/traces/${encodeURIComponent(traceId)}`, { signal }),
  );
}

export async function createChatConversation(): Promise<ChatConversationSummary> {
  return parseChatConversationSummary(
    await request("/v1/chat/conversations", { method: "POST" }),
  );
}

export async function fetchChatConversation(
  id: string,
  signal?: AbortSignal,
): Promise<ChatConversation> {
  return parseChatConversation(
    await request(`/v1/chat/conversations/${encodeURIComponent(id)}`, { signal }),
  );
}

export async function sendChatMessage(
  id: string,
  message: string,
): Promise<ChatAccepted> {
  return parseChatAccepted(
    await request(`/v1/chat/conversations/${encodeURIComponent(id)}/messages`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ message }),
    }),
  );
}
