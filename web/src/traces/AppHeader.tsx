import { Link, NavLink } from "react-router-dom";

import { ThemeSelect } from "../components/ThemeSelect";
import { logsPath, traceListPath } from "./routes";

export function AppHeader() {
  return (
    <header
      data-testid="app-header"
      className="shrink-0 border-b border-line bg-surface"
    >
      <div className="mx-auto flex h-14 w-full max-w-[96rem] items-center gap-3 px-4">
        <span
          aria-hidden
          className="flex size-6 items-center justify-center rounded border border-accent bg-accent-soft text-ui font-semibold text-accent"
        >
          T
        </span>
        <Link to={logsPath} className="flex items-baseline gap-2">
          <span className="text-heading font-semibold text-ink">Trail</span>
        </Link>
        <div className="ml-auto flex items-center gap-3">
          <NavLink
            to={logsPath}
            className={({ isActive }) =>
              `text-ui underline-offset-2 hover:text-ink hover:underline ${
                isActive ? "text-ink" : "text-ink-muted"
              }`
            }
          >
            Logs
          </NavLink>
          <NavLink
            to={traceListPath}
            className={({ isActive }) =>
              `text-ui underline-offset-2 hover:text-ink hover:underline ${
                isActive ? "text-ink" : "text-ink-muted"
              }`
            }
          >
            Traces
          </NavLink>
          <Link
            to="/about"
            className="text-ui text-ink-muted underline-offset-2 hover:text-ink hover:underline"
          >
            About
          </Link>
          <ThemeSelect />
        </div>
      </div>
    </header>
  );
}
