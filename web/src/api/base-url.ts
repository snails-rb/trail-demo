export function resolveApiBaseUrl(configured: string | undefined, hostname: string): string {
  const trimmed = (configured ?? "").trim().replace(/\/$/, "");
  if (trimmed.length > 0) {
    return trimmed;
  }
  if (hostname === "127.0.0.1" || hostname === "localhost") {
    return "http://127.0.0.1:3000";
  }
  throw new Error(
    "VITE_API_BASE_URL is required: the static UI and API use separate origins.",
  );
}
