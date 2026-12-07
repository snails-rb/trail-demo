import { useQuery } from "@tanstack/react-query";
import { useEffect, useRef, useState } from "react";
import { Link } from "react-router-dom";

import { fetchLogs } from "../api/client";
import { demoErrorMessage } from "../api/errors";
import type { LogRow } from "../api/log-types";
import { traceIdPattern } from "../api/types";
import { buttonClass } from "../components/buttonStyles";
import { ErrorNotice } from "../components/Notice";
import { Spinner } from "../components/Spinner";
import { traceDetailPath } from "../traces/routes";
import {
  addedLogRowKeys,
  formatLogBody,
  formatLogTimestamp,
  logRowKey,
  mergeLogRows,
} from "./formatLogLine";
import { levelClass } from "./logLevel";

const MAX_ROWS = 100;
const REFRESH_MS = 2_000;
const NEW_ROW_HIGHLIGHT_MS = 2_000;
const FOLLOW_THRESHOLD_PX = 24;

function cited(log: LogRow, citedIds: Set<string>): boolean {
  if (log.traceId !== null && citedIds.has(log.traceId)) {
    return true;
  }
  return log.requestId !== null && citedIds.has(log.requestId);
}

function tracePath(log: LogRow): string | null {
  if (log.traceId === null || !traceIdPattern.test(log.traceId)) {
    return null;
  }
  return traceDetailPath(log.traceId);
}

function rowBackground(isCited: boolean, isNew: boolean): string {
  if (isCited) {
    return "bg-accent-soft";
  }
  if (isNew) {
    return "bg-ink/10";
  }
  return "hover:bg-surface-raised";
}

export function LogStream({ citedIds }: { citedIds: Set<string> }) {
  const [paused, setPaused] = useState(false);
  const [rows, setRows] = useState<LogRow[]>([]);
  const [newKeys, setNewKeys] = useState<Set<string>>(new Set());
  const [hasNewRows, setHasNewRows] = useState(false);
  const scrollRef = useRef<HTMLDivElement>(null);
  const rowsRef = useRef<LogRow[]>([]);
  const loadedOnce = useRef(false);
  const highlightTimers = useRef<number[]>([]);
  const atBottomRef = useRef(true);

  const logs = useQuery({
    queryKey: ["logs"],
    queryFn: ({ signal }) => fetchLogs(MAX_ROWS, signal),
    refetchInterval: paused ? false : REFRESH_MS,
    refetchOnWindowFocus: !paused,
    refetchOnReconnect: !paused,
  });

  useEffect(() => {
    if (logs.data === undefined) {
      return;
    }
    const previous = rowsRef.current;
    const next = mergeLogRows(previous, logs.data.logs, MAX_ROWS);
    const firstLoad = !loadedOnce.current;
    loadedOnce.current = true;
    if (next === previous) {
      return;
    }
    rowsRef.current = next;
    setRows(next);
    if (firstLoad) {
      return;
    }

    // Only rows added after the first load are new; the initial stream should
    // not flash as if every row just arrived.
    const addedKeys = addedLogRowKeys(previous, next);
    if (addedKeys.length === 0) {
      return;
    }
    if (!atBottomRef.current) {
      setHasNewRows(true);
    }
    setNewKeys((current) => {
      const updated = new Set(current);
      for (const key of addedKeys) {
        updated.add(key);
      }
      return updated;
    });
    const timer = window.setTimeout(() => {
      setNewKeys((current) => {
        const updated = new Set(current);
        for (const key of addedKeys) {
          updated.delete(key);
        }
        return updated;
      });
      highlightTimers.current = highlightTimers.current.filter((id) => id !== timer);
    }, NEW_ROW_HIGHLIGHT_MS);
    highlightTimers.current.push(timer);
  }, [logs.data]);

  useEffect(() => {
    return () => {
      for (const timer of highlightTimers.current) {
        window.clearTimeout(timer);
      }
      highlightTimers.current = [];
    };
  }, []);

  useEffect(() => {
    if (rows.length === 0 || !atBottomRef.current) {
      return;
    }
    const container = scrollRef.current;
    if (container !== null) {
      container.scrollTop = container.scrollHeight;
    }
    setHasNewRows(false);
  }, [rows]);

  function handleScroll() {
    const container = scrollRef.current;
    if (container === null) {
      return;
    }
    const bottom =
      container.scrollHeight - container.scrollTop - container.clientHeight <=
      FOLLOW_THRESHOLD_PX;
    atBottomRef.current = bottom;
    if (bottom) {
      setHasNewRows(false);
    }
  }

  function jumpToLatest() {
    const container = scrollRef.current;
    if (container !== null) {
      container.scrollTop = container.scrollHeight;
    }
    atBottomRef.current = true;
    setHasNewRows(false);
  }

  function togglePaused() {
    if (paused) {
      void logs.refetch();
    }
    setPaused((value) => !value);
  }

  const showEmpty = !logs.isPending && !logs.isError && rows.length === 0;

  return (
    <section
      data-testid="log-stream"
      className="relative flex h-full min-h-0 flex-col overflow-hidden rounded-lg border border-line bg-canvas"
    >
      <header className="flex shrink-0 flex-wrap items-start justify-between gap-2 border-b border-line bg-surface px-3 py-2">
        <div className="min-w-0">
          <h2 className="text-ui font-semibold text-ink">Live logs</h2>
          <p className="mt-0.5 hidden font-mono text-meta text-ink-muted sm:block">
            <span className="text-log-info">$</span> tail -f log_records · UTC
          </p>
        </div>
        <div className="flex shrink-0 items-center gap-2">
          <span
            className={`flex items-center gap-1.5 text-meta uppercase tracking-wide ${
              paused ? "text-log-warn" : "text-log-info"
            }`}
          >
            <span
              aria-hidden
              className={`size-2 rounded-full ${paused ? "bg-log-warn" : "bg-log-info"}`}
            />
            {paused ? "Paused" : "Live"}
          </span>
          <button
            type="button"
            onClick={togglePaused}
            className={buttonClass("secondary", "compact")}
          >
            {paused ? "Resume" : "Pause"}
          </button>
        </div>
      </header>

      {logs.isError && rows.length === 0 ? (
        <div className="p-3">
          <ErrorNotice
            message={demoErrorMessage(logs.error)}
            onRetry={() => void logs.refetch()}
          />
        </div>
      ) : logs.isPending && rows.length === 0 ? (
        <div className="flex items-center gap-2 p-3 text-ui text-ink-muted">
          <Spinner label="Loading live logs" />
          Loading live logs…
        </div>
      ) : showEmpty ? (
        <div className="flex flex-1 items-center justify-center px-6 py-10">
          <div className="max-w-sm text-center">
            <p className="text-body font-medium text-ink">No log rows yet</p>
            <p className="mt-2 text-ui text-ink-muted">
              The demo driver runs every 30 seconds; the next cycle adds rows.
            </p>
          </div>
        </div>
      ) : (
        <div
          ref={scrollRef}
          onScroll={handleScroll}
          data-testid="log-lines"
          className="min-h-0 flex-1 overflow-y-auto px-2 py-1 font-mono"
        >
          {rows.map((log) => {
            const key = logRowKey(log);
            const isCited = cited(log, citedIds);
            const isNew = newKeys.has(key);
            const path = tracePath(log);
            return (
              <div
                key={key}
                data-testid="log-line"
                data-cited={isCited ? "true" : "false"}
                data-new={isNew ? "true" : "false"}
                className={`flex flex-col gap-0.5 rounded px-1 py-1 leading-5 transition-colors duration-500 ease-out sm:flex-row sm:items-start sm:gap-2 sm:py-0.5 ${rowBackground(
                  isCited,
                  isNew,
                )}`}
              >
                <div className="flex shrink-0 items-center gap-2">
                  <span className="text-meta text-ink-muted">
                    {formatLogTimestamp(log.ts)}
                  </span>
                  <span className={`text-meta uppercase sm:w-14 ${levelClass(log.level)}`}>
                    {log.level}
                  </span>
                </div>
                <p className="min-w-0 flex-1 whitespace-pre-wrap break-words text-meta text-ink">
                  {formatLogBody(log)}
                  {path === null ? null : (
                    <>
                      {" "}
                      <Link
                        to={path}
                        data-testid="log-trace-link"
                        className="text-accent underline-offset-2 hover:underline"
                      >
                        trace_id={log.traceId}
                      </Link>
                    </>
                  )}
                </p>
              </div>
            );
          })}
        </div>
      )}

      {hasNewRows ? (
        <button
          type="button"
          onClick={jumpToLatest}
          className={`absolute bottom-2 left-1/2 z-10 -translate-x-1/2 ${buttonClass("secondary", "compact")}`}
        >
          New logs ↓
        </button>
      ) : null}
    </section>
  );
}
