import { useState } from "react";
import {
  Navigate,
  Route,
  Routes,
  useLocation,
  useNavigate,
  useParams,
} from "react-router-dom";

import { traceIdPattern } from "../api/types";
import { EmptyState } from "../components/EmptyState";
import { LogWorkspace } from "../logs/LogWorkspace";
import { AboutScreen } from "./AboutScreen";
import { AppHeader } from "./AppHeader";
import { DemoBanner } from "./DemoBanner";
import { TraceDetailScreen } from "./TraceDetailScreen";
import { TraceListScreen } from "./TraceListScreen";
import { defaultTraceFilters, type TraceFilters } from "./filters";
import { logsPath, traceListPath } from "./routes";

type TraceHistoryState = {
  fromList?: boolean;
};

function TraceDetailRoute() {
  const { traceId = "" } = useParams();
  const location = useLocation();
  const navigate = useNavigate();
  const fromList = (location.state as TraceHistoryState | null)?.fromList === true;

  if (!traceIdPattern.test(traceId)) {
    return <NotFoundScreen />;
  }

  return (
    <TraceDetailScreen
      key={traceId}
      traceId={traceId}
      onBack={() => {
        if (fromList) {
          navigate(-1);
        } else {
          navigate(traceListPath, { replace: true });
        }
      }}
    />
  );
}

function NotFoundScreen() {
  const navigate = useNavigate();

  return (
    <EmptyState
      title="Page not found"
      description="The logs, trace list, and About are the pages in this demo."
      action={{
        label: "Go to the logs",
        onClick: () => navigate(logsPath, { replace: true }),
      }}
    />
  );
}

export function TrailApp() {
  const [filters, setFilters] = useState<TraceFilters>(defaultTraceFilters);
  // The chat state lives above the routes so client-side navigation, such as
  // opening the answer trace, does not start a new conversation. A reload
  // still drops it, which is the intended reset boundary.
  const [chatConversationId, setChatConversationId] = useState<string | null>(null);
  const [chatQuestion, setChatQuestion] = useState("");

  return (
    <div className="flex h-full flex-col">
      <DemoBanner />
      <AppHeader />
      <main className="min-h-0 flex-1 overflow-y-auto">
        <Routes>
          <Route path="/" element={<Navigate replace to={logsPath} />} />
          <Route
            path={logsPath}
            element={
              <LogWorkspace
                conversationId={chatConversationId}
                onConversationIdChange={setChatConversationId}
                question={chatQuestion}
                onQuestionChange={setChatQuestion}
              />
            }
          />
          <Route path="/chat" element={<Navigate replace to={logsPath} />} />
          <Route
            path={traceListPath}
            element={<TraceListScreen filters={filters} onFiltersChange={setFilters} />}
          />
          <Route path={`${traceListPath}/:traceId`} element={<TraceDetailRoute />} />
          <Route path="/about" element={<AboutScreen />} />
          <Route path="*" element={<NotFoundScreen />} />
        </Routes>
      </main>
    </div>
  );
}
