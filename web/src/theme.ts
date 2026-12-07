export type ThemeId = "dark" | "light";

export type ThemeOption = {
  id: ThemeId;
  label: string;
};

export const themeOptions: ThemeOption[] = [
  { id: "dark", label: "Dark" },
  { id: "light", label: "Light" },
];

const storageKey = "trail-theme";
const changeEvent = "trail-theme-change";

function isThemeId(value: string | undefined): value is ThemeId {
  return value === "dark" || value === "light";
}

export function currentTheme(): ThemeId {
  const value = document.documentElement.dataset.theme;
  return isThemeId(value) ? value : "dark";
}

export function applyTheme(theme: ThemeId) {
  document.documentElement.dataset.theme = theme;
  try {
    localStorage.setItem(storageKey, theme);
  } catch {
    // A blocked storage API must not prevent the visible theme change.
  }
  window.dispatchEvent(new Event(changeEvent));
}

export function subscribeTheme(onChange: () => void) {
  window.addEventListener(changeEvent, onChange);
  return () => window.removeEventListener(changeEvent, onChange);
}
