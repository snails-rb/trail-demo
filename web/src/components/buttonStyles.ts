export type ButtonVariant = "primary" | "secondary" | "danger";
export type ButtonSize = "compact" | "control" | "regular";

const variants: Record<ButtonVariant, string> = {
  primary:
    "border-accent bg-accent text-on-accent hover:border-accent-hover hover:bg-accent-hover",
  secondary:
    "border-line-strong bg-surface-raised text-ink-muted hover:border-ink-muted hover:text-ink",
  danger: "border-danger bg-surface text-danger hover:bg-danger-soft",
};

const sizes: Record<ButtonSize, string> = {
  compact: "px-2 py-1 text-ui font-medium",
  control: "px-3 py-1.5 text-ui font-medium",
  regular: "px-3 py-2 text-ui font-medium",
};

export function buttonClass(variant: ButtonVariant, size: ButtonSize = "compact") {
  return `inline-flex items-center justify-center rounded-md border transition-colors disabled:cursor-not-allowed disabled:opacity-50 ${variants[variant]} ${sizes[size]}`;
}
