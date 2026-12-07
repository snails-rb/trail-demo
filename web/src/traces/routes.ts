export const logsPath = "/logs";
export const traceListPath = "/traces";

export function traceDetailPath(traceId: string): string {
  return `/traces/${traceId}`;
}
