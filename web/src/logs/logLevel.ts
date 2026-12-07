// The log level is the strongest terminal cue. Each level maps to a Dracula
// role in dark mode and its Rosé Pine counterpart in light mode.
export function levelClass(level: string): string {
  const normalized = level.toLowerCase();
  if (normalized === "trace") {
    return "text-log-trace";
  }
  if (normalized === "debug") {
    return "text-log-debug";
  }
  if (normalized === "warn" || normalized === "warning") {
    return "text-log-warn";
  }
  if (normalized === "error") {
    return "text-log-error";
  }
  if (normalized === "fatal") {
    return "text-log-fatal";
  }
  if (normalized === "info") {
    return "text-log-info";
  }
  return "text-ink";
}
