// Session bootstrap — the demo has no login page. It asks the API for a
// session and, when none exists, sends the public demo operator token once.
// The app renders only after the signed cookie is in place.
import { useQuery } from "@tanstack/react-query";
import type { ReactNode } from "react";

import { ensureSession } from "../api/client";
import { demoErrorMessage } from "../api/errors";
import { ErrorNotice } from "../components/Notice";
import { Spinner } from "../components/Spinner";

type SessionBootstrapProps = {
  children: ReactNode;
};

export function SessionBootstrap({ children }: SessionBootstrapProps) {
  const session = useQuery({
    queryKey: ["session"],
    queryFn: ensureSession,
    staleTime: 5 * 60 * 1000,
    retry: false,
  });

  if (session.isPending) {
    return (
      <main className="flex min-h-full items-center justify-center px-4 py-10">
        <div className="flex items-center gap-3 text-body text-ink-muted">
          <Spinner label="Starting the demo session" />
          Starting the demo session…
        </div>
      </main>
    );
  }

  if (session.isError) {
    return (
      <main className="flex min-h-full items-center justify-center px-4 py-10">
        <div className="w-full max-w-xl">
          <ErrorNotice
            message={`The demo session could not start. ${demoErrorMessage(session.error)}`}
            onRetry={() => void session.refetch()}
          />
        </div>
      </main>
    );
  }

  return <>{children}</>;
}
