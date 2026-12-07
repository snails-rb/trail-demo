export function Spinner({ label }: { label: string }) {
  return (
    <span
      role="status"
      aria-label={label}
      className="inline-block size-3.5 animate-spin rounded-full border-2 border-ink-muted border-t-transparent align-[-0.1em]"
    />
  );
}
