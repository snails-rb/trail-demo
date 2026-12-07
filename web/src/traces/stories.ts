import type { TraceSummary } from "../api/types";

// The trace list leads with what the operation did, then the operation name and
// identity. Known app operations get a sentence that a first-time reader can
// follow; an unknown operation falls back to its shape.
const stories: Record<string, string> = {
  "POST /v1/chat/conversations/:id/messages":
    "The BFF sent the question to the agent; the SQL ran after the response.",
  "POST /demo/traffic":
    "A demo cycle read the logs and queued the count, slow, and failure jobs.",
  "GET /demo/work":
    "The demo driver called the app's own workload route.",
  "DemoTrafficJob process":
    "The demo driver read the log count and queued three real jobs.",
  "DemoSlowJob process":
    "Slept 1.2 seconds so the queue has a slow job to show.",
  "DemoFailureJob process":
    "Raised an error so the queue records a real job failure.",
  "CountTraceSpansJob process":
    "Counted the stored spans and wrote a log line.",
};

function fallback(name: string): string {
  if (/^(GET|POST|PUT|PATCH|DELETE) /.test(name)) {
    return "A request the app traced.";
  }
  if (name.endsWith(" process")) {
    return "A background job the app traced.";
  }
  return "An app operation the app traced.";
}

export function traceStory(trace: TraceSummary): string {
  const known = stories[trace.name];
  if (known !== undefined) {
    return known;
  }
  if (trace.errorCount > 0) {
    return `${fallback(trace.name)} One span reported an error.`;
  }
  return fallback(trace.name);
}
