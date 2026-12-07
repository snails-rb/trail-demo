import { buttonClass } from "./buttonStyles";

type EmptyStateProps = {
  title: string;
  description: string;
  action?: { label: string; onClick: () => void };
};

export function EmptyState({ title, description, action }: EmptyStateProps) {
  return (
    <div className="flex flex-1 items-center justify-center px-6 py-10">
      <div className="max-w-sm text-center">
        <p className="text-body font-medium text-ink">{title}</p>
        <p className="mt-2 text-ui text-ink-muted">{description}</p>
        {action === undefined ? null : (
          <button
            type="button"
            onClick={action.onClick}
            className={`mt-4 ${buttonClass("primary", "regular")}`}
          >
            {action.label}
          </button>
        )}
      </div>
    </div>
  );
}
