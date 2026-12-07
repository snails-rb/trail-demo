import { useSyncExternalStore } from "react";

import { applyTheme, currentTheme, subscribeTheme, themeOptions, type ThemeId } from "../theme";

export function ThemeSelect() {
  const theme = useSyncExternalStore(subscribeTheme, currentTheme, () => "dark");

  return (
    <select
      aria-label="Theme"
      value={theme}
      onChange={(event) => applyTheme(event.target.value as ThemeId)}
      className="rounded border border-line-strong bg-surface px-2 py-1 text-ui text-ink focus:border-accent"
    >
      {themeOptions.map((option) => (
        <option key={option.id} value={option.id}>
          {option.label}
        </option>
      ))}
    </select>
  );
}
