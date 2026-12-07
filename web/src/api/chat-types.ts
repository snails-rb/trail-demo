// The chat BFF returns conversation shapes from the private query agent.
// Parsers keep the screens on one shape and fail loudly on an out-of-contract
// response; optional evidence fields stay optional so a richer agent answer
// does not break the chat.
import { ApiError } from "./errors";
import { isRecord, optionalNumber, optionalText, record, text } from "./parse";
import type { ScalarValue } from "./types";

export type ChatMessageRole = "user" | "assistant";

export type ChatEvidence = {
  sql: string | null;
  columns: string[];
  rows: ScalarValue[][];
  rowCount: number | null;
  truncated: boolean;
  traceId: string | null;
};

export type ChatMessage = {
  role: ChatMessageRole;
  messageId: string | null;
  content: string | null;
  status: string | null;
  reply: string | null;
  answer: string | null;
  elapsedS: number | null;
  evidence: ChatEvidence | null;
};

export type ChatConversation = {
  id: string;
  createdAt: string;
  messages: ChatMessage[];
};

export type ChatConversationSummary = {
  id: string;
  createdAt: string;
  preview: string;
};

export type ChatAccepted = {
  messageId: string;
  status: string;
  pollAfterMs: number;
};

function scalar(value: unknown): ScalarValue {
  if (
    value === null ||
    typeof value === "string" ||
    typeof value === "number" ||
    typeof value === "boolean"
  ) {
    return value;
  }
  return String(value);
}

function parseSql(value: unknown): string | null {
  if (typeof value === "string") {
    return value;
  }
  if (!Array.isArray(value)) {
    return null;
  }
  const statements: string[] = [];
  for (const item of value) {
    if (isRecord(item) && typeof item["sql"] === "string") {
      statements.push(item["sql"]);
    }
  }
  return statements.length > 0 ? statements.join("\n\n") : null;
}

function parseEvidence(value: unknown): ChatEvidence | null {
  if (!isRecord(value)) {
    return null;
  }
  const columns = Array.isArray(value["columns"])
    ? value["columns"].filter((item): item is string => typeof item === "string")
    : [];
  const rows = Array.isArray(value["rows"])
    ? value["rows"]
        .filter(Array.isArray)
        .map((row) => row.map((cell) => scalar(cell)))
    : [];
  return {
    sql: parseSql(value["sql"]),
    columns,
    rows,
    rowCount: optionalNumber(value["row_count"]),
    truncated: value["truncated"] === true,
    traceId: optionalText(value["trace_id"]),
  };
}

function parseMessage(value: unknown): ChatMessage {
  const message = record(value, "chat message");
  const role = message["role"];
  if (role !== "user" && role !== "assistant") {
    throw new ApiError(500, "The API returned an unexpected chat message role.");
  }
  return {
    role,
    messageId: optionalText(message["message_id"]),
    content: optionalText(message["content"]),
    status: optionalText(message["status"]),
    reply: optionalText(message["reply"]),
    answer: optionalText(message["answer"]),
    elapsedS: optionalNumber(message["elapsed_s"]),
    evidence: parseEvidence(message["evidence"]),
  };
}

export function parseChatConversationSummary(value: unknown): ChatConversationSummary {
  const summary = record(value, "conversation summary");
  return {
    id: text(summary["id"], "conversation id"),
    createdAt: text(summary["created_at"], "conversation created_at"),
    preview: optionalText(summary["preview"]) ?? "",
  };
}

export function parseChatConversation(value: unknown): ChatConversation {
  const conversation = record(value, "conversation");
  if (!Array.isArray(conversation["messages"])) {
    throw new ApiError(500, "The API response is missing messages.");
  }
  return {
    id: text(conversation["id"], "conversation id"),
    createdAt: text(conversation["created_at"], "conversation created_at"),
    messages: conversation["messages"].map(parseMessage),
  };
}

export function parseChatAccepted(value: unknown): ChatAccepted {
  const accepted = record(value, "chat accepted response");
  return {
    messageId: text(accepted["message_id"], "message_id"),
    status: text(accepted["status"], "status"),
    pollAfterMs: optionalNumber(accepted["poll_after_ms"]) ?? 1_000,
  };
}
