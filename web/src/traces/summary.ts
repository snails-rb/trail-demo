import { formatCount, formatDurationNanoseconds } from "../api/format";
import type { Waterfall } from "./waterfall";

// The detail page opens with one paragraph that explains the shape before the
// reader scans the waterfall. The important case is a request that answered
// quickly while an asynchronous agent kept working past the response.
export function traceSummaryText(waterfall: Waterfall): string {
  if (waterfall.rows.length === 0) {
    return "This trace has no spans.";
  }

  const root = waterfall.root;
  const total = waterfall.durationNano;
  const errors = waterfall.rows.filter((row) => row.error).length;
  const errorNote =
    errors === 0
      ? ""
      : ` ${formatCount(errors, "span", "spans")} reported an error; the first error is selected below.`;

  if (root === null) {
    return `This trace has ${formatCount(waterfall.rows.length, "span", "spans")} over ${formatDurationNanoseconds(total)}.${errorNote}`;
  }

  const rootDuration = root.durationNano ?? 0;
  const continuedAfterResponse =
    total - rootDuration >= 1_000_000 && rootDuration < total / 2;
  const agentWork = waterfall.rows.some(
    (row) =>
      row.span.name === "query_agent.request" || row.span.name === "internal.query",
  );

  if (continuedAfterResponse) {
    const reason = agentWork
      ? "the agent's work continued after the response"
      : "work continued after the response";
    const request = /^(GET|POST|PUT|PATCH|DELETE) /.test(root.name);
    const verb = request ? "answered" : "finished";
    return `${root.name} ${verb} in ${formatDurationNanoseconds(rootDuration)}; the trace lasted ${formatDurationNanoseconds(total)} because ${reason}.${errorNote}`;
  }

  return `The root span handled the trace in ${formatDurationNanoseconds(rootDuration)} over ${formatCount(waterfall.rows.length, "span", "spans")}.${errorNote}`;
}
