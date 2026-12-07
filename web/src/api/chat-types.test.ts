import { describe, expect, it } from "vitest";

import { ApiError } from "./errors";
import {
  parseChatAccepted,
  parseChatConversation,
  parseChatConversationSummary,
} from "./chat-types";

const conversationBody = {
  id: "c_12345678",
  created_at: "2026-12-01 10:00:00",
  messages: [
    {
      role: "user",
      content: "Which service had the most errors?",
      message_id: "m_123456789012",
    },
    {
      role: "assistant",
      message_id: "m_123456789012",
      status: "answered",
      reply: "I ran the query below.",
      answer: "The top services by error count were demo-api (3).",
      elapsed_s: 0.1,
      evidence: {
        sql: "SELECT service, COUNT(*) AS errors FROM log_error GROUP BY service",
        columns: ["service", "errors"],
        rows: [["demo-api", 3]],
        row_count: 1,
        truncated: false,
        trace_id: "0".repeat(31) + "1",
      },
    },
  ],
};

// The mock agent returns one SQL string and the result rows; the parser keeps
// both for the answer card.
describe("chat response parsers", () => {
  it("parses a completed assistant answer with evidence", () => {
    const conversation = parseChatConversation(conversationBody);
    expect(conversation.id).toBe("c_12345678");
    expect(conversation.messages).toHaveLength(2);
    const assistant = conversation.messages[1];
    expect(assistant.role).toBe("assistant");
    expect(assistant.status).toBe("answered");
    expect(assistant.answer).toContain("top services");
    expect(assistant.evidence?.sql).toContain("SELECT service");
    expect(assistant.evidence?.columns).toEqual(["service", "errors"]);
    expect(assistant.evidence?.rows).toEqual([["demo-api", 3]]);
    expect(assistant.evidence?.traceId).toBe("0".repeat(31) + "1");
  });

  // The real agent reports the SQL trace as an array of records; the parser
  // joins the statements so the answer card still has one SQL block.
  it("joins the real agent's SQL trace array", () => {
    const body = JSON.parse(JSON.stringify(conversationBody));
    body.messages[1].evidence.sql = [
      { seq: 1, sql: "SELECT 1" },
      { seq: 2, sql: "SELECT 2" },
    ];
    const conversation = parseChatConversation(body);
    expect(conversation.messages[1].evidence?.sql).toBe("SELECT 1\n\nSELECT 2");
  });

  it("keeps a message without evidence", () => {
    const body = JSON.parse(JSON.stringify(conversationBody));
    delete body.messages[1].evidence;
    const conversation = parseChatConversation(body);
    expect(conversation.messages[1].evidence).toBeNull();
  });

  it("rejects a conversation without messages", () => {
    expect(() => parseChatConversation({ id: "c_12345678" })).toThrow(ApiError);
  });

  it("rejects an unknown message role", () => {
    expect(() =>
      parseChatConversation({
        id: "c_12345678",
        created_at: "2026-12-01 10:00:00",
        messages: [{ role: "system", content: "hi" }],
      }),
    ).toThrow(ApiError);
  });

  it("parses the conversation summary and the accepted message response", () => {
    expect(
      parseChatConversationSummary({ id: "c_12345678", created_at: "2026-12-01 10:00:00" }),
    ).toMatchObject({ id: "c_12345678", preview: "" });
    expect(
      parseChatAccepted({ message_id: "m_123456789012", status: "answered", poll_after_ms: 1000 }),
    ).toEqual({ messageId: "m_123456789012", status: "answered", pollAfterMs: 1000 });
  });
});
