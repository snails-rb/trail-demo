import { useCallback, useState } from "react";

import { ChatPanel } from "../chat/ChatPanel";
import { LogStream } from "./LogStream";

type LogWorkspaceProps = {
  conversationId: string | null;
  onConversationIdChange: (conversationId: string) => void;
  question: string;
  onQuestionChange: (question: string) => void;
};

export function LogWorkspace({
  conversationId,
  onConversationIdChange,
  question,
  onQuestionChange,
}: LogWorkspaceProps) {
  const [citedIds, setCitedIds] = useState<Set<string>>(new Set());
  const handleCitedIds = useCallback((ids: Set<string>) => {
    setCitedIds(ids);
  }, []);

  return (
    <div
      data-testid="log-workspace"
      className="mx-auto flex h-full min-h-0 w-full max-w-[96rem] flex-col px-4 py-3"
    >
      <h1 className="sr-only">Trail live logs</h1>
      <div className="grid min-h-0 flex-1 grid-cols-1 grid-rows-[minmax(0,40%)_minmax(0,60%)] gap-3 lg:grid-cols-[1.2fr_0.8fr] lg:grid-rows-1">
        <div id="logs" className="min-h-0 min-w-0">
          <LogStream citedIds={citedIds} />
        </div>
        <div className="min-h-0 min-w-0">
          <ChatPanel
            conversationId={conversationId}
            onConversationIdChange={onConversationIdChange}
            question={question}
            onQuestionChange={onQuestionChange}
            onCitedIdsChange={handleCitedIds}
          />
        </div>
      </div>
    </div>
  );
}
