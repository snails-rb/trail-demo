import "@fontsource-variable/jetbrains-mono";
import "./index.css";

import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { BrowserRouter } from "react-router-dom";

import { ApiError } from "./api/errors";
import { SessionBootstrap } from "./session/SessionBootstrap";
import { TrailApp } from "./traces/TrailApp";

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 5_000,
      retry: (failureCount, error) => {
        if (error instanceof ApiError) {
          if (
            error.status === 0 ||
            error.status === 502 ||
            error.status === 503 ||
            error.status === 504
          ) {
            return failureCount < 1;
          }
          return false;
        }
        return failureCount < 1;
      },
    },
    mutations: {
      retry: false,
    },
  },
});

const rootElement = document.getElementById("root");
if (rootElement === null) {
  throw new Error("The root element is missing.");
}

createRoot(rootElement).render(
  <StrictMode>
    <QueryClientProvider client={queryClient}>
      <BrowserRouter>
        <SessionBootstrap>
          <TrailApp />
        </SessionBootstrap>
      </BrowserRouter>
    </QueryClientProvider>
  </StrictMode>,
);
