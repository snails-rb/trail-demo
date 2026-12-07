import type { ScalarBag, ScalarValue, SpanEvent, TraceSpan } from "../api/types";

export type SpanException = {
  type: string | null;
  message: string | null;
  stacktrace: string | null;
};

// Parameterized text is opt-in. A statement without a placeholder has only
// the low-cardinality summary, so read it as the last fallback instead of
// showing "No SQL on this span".
const sqlKeys = ["db.query.text", "db.statement", "db.query.summary"];

export function sqlOf(span: TraceSpan): string | null {
  for (const key of sqlKeys) {
    const value = span.attributes[key];
    if (typeof value === "string" && value.trim().length > 0) {
      return value;
    }
  }
  return null;
}

function textAttribute(attributes: ScalarBag, key: string): string | null {
  const value = attributes[key];
  return typeof value === "string" && value.length > 0 ? value : null;
}

// Any event that carries an exception is rendered as an exception, even if an
// external SDK used its own event name.
export function exceptionOf(event: SpanEvent): SpanException | null {
  const type = textAttribute(event.attributes, "exception.type");
  const message = textAttribute(event.attributes, "exception.message");
  const stacktrace = textAttribute(event.attributes, "exception.stacktrace");
  if (event.name !== "exception" && type === null && message === null && stacktrace === null) {
    return null;
  }
  return { type, message, stacktrace };
}

export function attributeEntries(bag: ScalarBag): Array<[string, ScalarValue]> {
  return Object.entries(bag).sort(([left], [right]) => left.localeCompare(right));
}
