import { buttonClass } from "./buttonStyles";

type ErrorNoticeProps = {
  message: string;
  onRetry?: () => void;
  retryLabel?: string;
};

export function ErrorNotice({ message, onRetry, retryLabel = "Retry" }: ErrorNoticeProps) {
  return (
    <div
      role="alert"
      className="flex flex-wrap items-center justify-between gap-2 rounded-md border border-danger bg-danger-soft px-3 py-2 text-ui text-danger"
    >
      <span>{message}</span>
      {onRetry === undefined ? null : (
        <button type="button" onClick={onRetry} className={buttonClass("danger", "compact")}>
          {retryLabel}
        </button>
      )}
    </div>
  );
}
