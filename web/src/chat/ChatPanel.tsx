import { useMutation, useQuery } from "@tanstack/react-query";
import { type KeyboardEvent, useEffect, useMemo, useRef } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";

import {
  createChatConversation,
  fetchChatConversation,
  sendChatMessage,
} from "../api/client";
import type { ChatMessage } from "../api/chat-types";
import { chatErrorMessage } from "../api/errors";
import { traceIdPattern, type ScalarValue } from "../api/types";
import { ErrorNotice } from "../components/Notice";
import { Spinner } from "../components/Spinner";
import { buttonClass } from "../components/buttonStyles";
import { TraceCard } from "./TraceCard";

const SUGGESTED_QUESTIONS = [
  "What did the app do in the last 10 minutes?",
  "Which request was slowest?",
  "Which job failed?",
];

const EMPTY_MESSAGES: ChatMessage[] = [];

function cellText(value: ScalarValue): string {
  return value === null ? "NULL" : String(value);
}

function Evidence({ message }: { message: ChatMessage }) {
  const evidence = message.evidence;
  if (evidence === null) {
    return null;
  }

  return (
    <div className="mt-3 space-y-2 border-t border-line pt-3">
      {evidence.sql === null ? null : (
        <details className="rounded border border-line bg-surface-inset">
          <summary className="cursor-pointer px-2 py-1.5 text-meta uppercase tracking-wide text-ink-muted">
            SQL
          </summary>
          <pre
            data-testid="chat-sql"
            className="max-h-60 overflow-auto whitespace-pre-wrap break-words border-t border-line p-2 text-code text-ink-muted"
          >
            {evidence.sql}
          </pre>
        </details>
      )}
      {evidence.columns.length === 0 || evidence.rows.length === 0 ? null : (
        <details className="rounded border border-line bg-surface-inset">
          <summary className="cursor-pointer px-2 py-1.5 text-meta uppercase tracking-wide text-ink-muted">
            Result · {evidence.rowCount ?? evidence.rows.length} rows
          </summary>
          <div className="max-h-80 overflow-auto border-t border-line">
            <table className="w-full border-collapse text-ui">
              <thead>
                <tr className="border-b border-line text-left text-meta uppercase tracking-wide text-ink-muted">
                  {evidence.columns.map((column, columnIndex) => (
                    <th key={columnIndex} className="whitespace-nowrap px-2 py-1 font-normal">
                      {column}
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody>
                {evidence.rows.map((row, rowIndex) => (
                  <tr key={rowIndex} className="border-b border-line last:border-b-0">
                    {row.map((value, columnIndex) => (
                      <td key={columnIndex} className="whitespace-nowrap px-2 py-1 text-ink">
                        {cellText(value)}
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </details>
      )}
    </div>
  );
}

function AssistantMessage({ message }: { message: ChatMessage }) {
  const pending = message.status === "queued" || message.status === "running";
  const answer = message.answer ?? "";
  const reply = message.reply ?? "";
  const evidenceTraceId = message.evidence?.traceId ?? null;
  const traceId =
    evidenceTraceId !== null && traceIdPattern.test(evidenceTraceId)
      ? evidenceTraceId
      : null;

  return (
    <article data-testid="chat-message" className="space-y-2">
      {pending ? (
        <div className="flex items-center gap-2 text-ui text-ink-muted">
          <Spinner label="Waiting for the agent" />
          The agent is working…
        </div>
      ) : answer.length > 0 ? (
        <div data-testid="chat-answer" className="markdown">
          <ReactMarkdown remarkPlugins={[remarkGfm]}>{answer}</ReactMarkdown>
        </div>
      ) : (
        <p
          data-testid="chat-answer"
          className="whitespace-pre-wrap break-words text-ui text-ink"
        >
          {reply.length > 0 ? reply : "The agent did not return an answer."}
        </p>
      )}
      {pending ? null : <Evidence message={message} />}
      {pending || traceId === null ? null : <TraceCard traceId={traceId} />}
    </article>
  );
}

type ChatPanelProps = {
  conversationId: string | null;
  onConversationIdChange: (conversationId: string) => void;
  question: string;
  onQuestionChange: (question: string) => void;
  onCitedIdsChange: (ids: Set<string>) => void;
};

export function ChatPanel({
  conversationId,
  onConversationIdChange,
  question,
  onQuestionChange,
  onCitedIdsChange,
}: ChatPanelProps) {
  const started = useRef(false);
  const threadRef = useRef<HTMLDivElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  const create = useMutation({
    mutationFn: createChatConversation,
    onSuccess: (conversation) => {
      onConversationIdChange(conversation.id);
    },
  });

  useEffect(() => {
    if (conversationId !== null || started.current) {
      return;
    }
    started.current = true;
    create.mutate();
  }, [conversationId, create]);

  const conversation = useQuery({
    queryKey: ["chat", conversationId],
    queryFn: ({ signal }) => fetchChatConversation(conversationId as string, signal),
    enabled: conversationId !== null,
    refetchInterval: (query) => {
      const data = query.state.data;
      if (data === undefined) {
        return false;
      }
      const waiting = data.messages.some(
        (message) =>
          message.role === "assistant" &&
          (message.status === "queued" || message.status === "running"),
      );
      return waiting ? 1_000 : false;
    },
  });

  const messages = conversation.data?.messages ?? EMPTY_MESSAGES;
  const pending = messages.some(
    (message) =>
      message.role === "assistant" &&
      (message.status === "queued" || message.status === "running"),
  );

  const citedIds = useMemo(() => {
    const ids = new Set<string>();
    const last = [...messages]
      .reverse()
      .find((message) => message.role === "assistant" && message.evidence !== null);
    const evidence = last?.evidence;
    if (evidence === undefined || evidence === null) {
      return ids;
    }
    if (evidence.traceId !== null) {
      ids.add(evidence.traceId);
    }
    const columns = evidence.columns.map((column) => column.toLowerCase());
    const traceIndex = columns.indexOf("trace_id");
    const requestIndex = columns.indexOf("request_id");
    for (const row of evidence.rows) {
      if (traceIndex >= 0) {
        const value = row[traceIndex];
        if (typeof value === "string") {
          ids.add(value);
        }
      }
      if (requestIndex >= 0) {
        const value = row[requestIndex];
        if (typeof value === "string") {
          ids.add(value);
        }
      }
    }
    return ids;
  }, [messages]);

  useEffect(() => {
    onCitedIdsChange(citedIds);
  }, [citedIds, onCitedIdsChange]);

  useEffect(() => {
    const thread = threadRef.current;
    if (thread === null) {
      return;
    }
    if (messages.length === 0) {
      thread.scrollTop = 0;
      return;
    }
    thread.scrollTop = thread.scrollHeight;
  }, [messages.length, pending]);

  useEffect(() => {
    const textarea = textareaRef.current;
    if (textarea === null) {
      return;
    }
    textarea.style.height = "auto";
    textarea.style.height = `${Math.min(textarea.scrollHeight, 160)}px`;
  }, [question]);

  const send = useMutation({
    mutationFn: (message: string) => sendChatMessage(conversationId as string, message),
    onSuccess: () => {
      onQuestionChange("");
      void conversation.refetch();
    },
  });

  function ask(value: string) {
    const message = value.trim();
    if (message.length === 0 || conversationId === null || send.isPending) {
      return;
    }
    send.mutate(message);
  }

  function handleKeyDown(event: KeyboardEvent<HTMLTextAreaElement>) {
    if (event.key !== "Enter" || event.shiftKey) {
      return;
    }
    if (event.nativeEvent.isComposing) {
      return;
    }
    event.preventDefault();
    ask(question);
  }

  const suggestionDisabled = conversationId === null || pending || send.isPending;
  const sendDisabled =
    suggestionDisabled || question.trim().length === 0;

  return (
    <section
      data-testid="chat-panel"
      className="flex h-full min-h-0 flex-col overflow-hidden rounded-lg border border-line bg-surface"
    >
      <header className="shrink-0 border-b border-line px-3 py-2">
        <h2 className="text-ui font-semibold text-ink">Ask the agent</h2>
        <p className="mt-0.5 break-words text-meta text-ink-muted">
          Ask about the live logs. Each answer shows its SQL and trace.
        </p>
      </header>

      <div
        ref={threadRef}
        data-testid="chat-thread"
        className="min-h-0 flex-1 overflow-y-auto px-3 py-3"
      >
        {create.isError ? (
          <div className="mb-3">
            <ErrorNotice
              message={chatErrorMessage(create.error)}
              onRetry={() => create.mutate()}
              retryLabel="Start a conversation"
            />
          </div>
        ) : null}
        {conversation.isError ? (
          <div className="mb-3">
            <ErrorNotice
              message={chatErrorMessage(conversation.error)}
              onRetry={() => void conversation.refetch()}
            />
          </div>
        ) : null}
        {send.isError ? (
          <div className="mb-3">
            <ErrorNotice message={chatErrorMessage(send.error)} />
          </div>
        ) : null}

        {messages.length === 0 ? (
          <div className="mx-auto flex w-full max-w-md flex-col items-center gap-3 py-4 text-center sm:py-6">
            <div>
              <p className="text-body font-medium text-ink">Ask the live logs</p>
              <p className="mt-1 hidden text-ui text-ink-muted sm:block">
                Pick a question. The answer shows the SQL and trace of the analysis.
              </p>
            </div>
            <div className="flex w-full flex-col gap-2">
              {SUGGESTED_QUESTIONS.map((suggested) => (
                <button
                  key={suggested}
                  type="button"
                  data-testid="suggested-question"
                  disabled={suggestionDisabled}
                  onClick={() => ask(suggested)}
                  className="w-full rounded-lg border border-line bg-surface-raised px-3 py-2 text-ui text-ink transition-colors hover:border-accent hover:text-accent disabled:cursor-not-allowed disabled:opacity-50"
                >
                  {suggested}
                </button>
              ))}
            </div>
          </div>
        ) : (
          <div className="space-y-5">
            {messages.map((message, index) =>
              message.role === "user" ? (
                <div key={index} className="flex justify-end">
                  <p
                    data-testid="chat-message"
                    className="max-w-[85%] whitespace-pre-wrap rounded-lg border border-line bg-surface-raised px-3 py-2 text-ui text-ink"
                  >
                    {message.content}
                  </p>
                </div>
              ) : (
                <AssistantMessage key={index} message={message} />
              ),
            )}
          </div>
        )}

        {conversationId === null && !create.isError ? (
          <div className="flex items-center gap-2 pt-4 text-ui text-ink-muted">
            <Spinner label="Starting a conversation" />
            Starting a demo conversation…
          </div>
        ) : null}
      </div>

      <form
        className="shrink-0 border-t border-line bg-surface p-3"
        onSubmit={(event) => {
          event.preventDefault();
          ask(question);
        }}
      >
        <div className="rounded-lg border border-line-strong bg-surface-inset p-2 focus-within:border-accent">
          <textarea
            ref={textareaRef}
            id="chat-question"
            data-testid="chat-input"
            aria-label="Question"
            rows={3}
            value={question}
            onChange={(event) => onQuestionChange(event.target.value)}
            onKeyDown={handleKeyDown}
            placeholder="Ask about the live logs…"
            className="block max-h-40 min-h-[4.5rem] w-full resize-none overflow-y-auto bg-transparent px-1 py-1 text-ui text-ink placeholder:text-ink-placeholder focus:outline-none"
          />
          <div className="mt-1 flex items-center justify-end gap-2 sm:justify-between">
            <span className="hidden text-meta text-ink-muted sm:inline">
              Enter to send · Shift+Enter for a new line
            </span>
            <button
              type="submit"
              data-testid="chat-send"
              disabled={sendDisabled}
              className={buttonClass("primary", "control")}
            >
              {send.isPending ? "Sending…" : "Send"}
            </button>
          </div>
        </div>
      </form>
    </section>
  );
}
