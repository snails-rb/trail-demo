import type { TraceStatus } from "../api/types";

const tones: Record<TraceStatus, string> = {
  ok: "border-success bg-success-soft text-success",
  error: "border-danger bg-danger-soft text-danger",
  unset: "border-line-strong bg-surface-raised text-ink-muted",
};

const labels: Record<TraceStatus, string> = {
  ok: "OK",
  error: "Error",
  unset: "Unset",
};

export function StatusBadge({
  status,
  testId,
}: {
  status: TraceStatus;
  testId?: string;
}) {
  return (
    <span
      data-testid={testId}
      className={`inline-flex items-center rounded-full border px-2 py-0.5 text-meta font-medium tracking-wide ${tones[status]}`}
    >
      {labels[status]}
    </span>
  );
}
