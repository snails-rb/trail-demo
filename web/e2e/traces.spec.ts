import { readFileSync } from "node:fs";

import { expect, test } from "@playwright/test";

const APP_URL = "http://127.0.0.1:3000";
const INGEST_TOKEN = "web-e2e-token";
const CHECKOUT_TRACE_ID = "a".repeat(32);
const CHAT_TRACE_ID = "c".repeat(32);

type FixtureEvent = {
  timeUnixNano?: string;
};

type FixtureSpan = {
  startTimeUnixNano: string;
  endTimeUnixNano: string;
  events?: FixtureEvent[];
};

type FixtureScope = {
  spans: FixtureSpan[];
};

type FixtureResource = {
  scopeSpans: FixtureScope[];
};

type TraceFixture = {
  resourceSpans: FixtureResource[];
};

function shiftFixtureTimes(body: TraceFixture, nowMs: number): TraceFixture {
  let latestStart = 0n;
  for (const resource of body.resourceSpans) {
    for (const scope of resource.scopeSpans) {
      for (const span of scope.spans) {
        const start = BigInt(span.startTimeUnixNano);
        if (start > latestStart) {
          latestStart = start;
        }
      }
    }
  }

  // Put the newest trace one minute in the past so the default 24-hour range
  // and the 1-hour range both include the fixture.
  const offset = BigInt(nowMs) * 1_000_000n - 60_000_000_000n - latestStart;
  for (const resource of body.resourceSpans) {
    for (const scope of resource.scopeSpans) {
      for (const span of scope.spans) {
        span.startTimeUnixNano = (BigInt(span.startTimeUnixNano) + offset).toString();
        span.endTimeUnixNano = (BigInt(span.endTimeUnixNano) + offset).toString();
        for (const event of span.events ?? []) {
          if (event.timeUnixNano !== undefined) {
            event.timeUnixNano = (BigInt(event.timeUnixNano) + offset).toString();
          }
        }
      }
    }
  }
  return body;
}

const fixtureBody = JSON.parse(
  readFileSync(new URL("./fixtures/traces.json", import.meta.url), "utf8"),
) as TraceFixture;

test.beforeAll(async ({ request }) => {
  const response = await request.post(`${APP_URL}/v1/traces`, {
    headers: {
      Authorization: `Bearer ${INGEST_TOKEN}`,
      "Content-Type": "application/json",
    },
    data: shiftFixtureTimes(fixtureBody, Date.now()),
  });
  expect(response.ok()).toBe(true);
});

test("shows Trail's own traces as a flat list", async ({ page }) => {
  await page.goto("/traces");
  await expect(page).toHaveURL(/\/traces$/);

  // The default view is a flat list of the app's own traces, not the fixture
  // services, and the seeded question trace is one of the rows.
  await expect(page.getByTestId("trace-list")).toContainText(
    "POST /v1/chat/conversations/:id/messages",
  );
  await expect(page.getByTestId("trace-row").filter({ hasText: "checkout-api" })).toHaveCount(0);
  await expect(page.getByTestId("errors-only")).toBeVisible();
  await expect(page.getByTestId("refresh-traces")).toBeVisible();
  await expect(page.getByTestId("trace-row").first()).toBeVisible();
});

test("filters the trace list", async ({ page }) => {
  await page.goto("/traces");
  await page.getByLabel("Operation").selectOption("POST /v1/chat/conversations/:id/messages");
  await expect(page.getByTestId("trace-row")).toHaveCount(1);
  await expect(
    page.getByTestId("trace-row").getByText(
      "POST /v1/chat/conversations/:id/messages",
      { exact: true },
    ),
  ).toBeVisible();

  await page.getByRole("button", { name: "Clear filters" }).click();
  await page.getByTestId("errors-only").click();
  await expect(page.getByText("No traces match these filters")).toBeVisible();
});

test("opens the question trace and explains the async agent work", async ({
  page,
}) => {
  await page.goto("/traces");
  await page
    .getByTestId("trace-row")
    .filter({ hasText: "POST /v1/chat/conversations/:id/messages" })
    .click();

  await expect(page).toHaveURL(new RegExp(`/traces/${CHAT_TRACE_ID}$`));
  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(page.getByTestId("trace-summary")).toContainText(
    "answered in 9.26 ms; the trace lasted 6.66 s",
  );
  await expect(page.getByTestId("trace-summary")).toContainText(
    "the agent's work continued after the response",
  );
  await expect(page.getByTestId("framework-note")).toBeVisible();
  await expect(page.getByTestId("back-to-logs")).toHaveAttribute("href", "/logs");

  // The slow agent call, not the 9 ms root, is the key span.
  await expect(
    page.getByTestId("span-row").filter({ hasText: "query_agent.request" }),
  ).toHaveAttribute("aria-pressed", "true");
});

test("opens the waterfall from the list and browser back returns to it", async ({
  page,
}) => {
  await page.goto("/traces");
  await page
    .getByTestId("trace-row")
    .filter({ hasText: "POST /v1/chat/conversations/:id/messages" })
    .click();

  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(page).toHaveURL(new RegExp(`/traces/${CHAT_TRACE_ID}$`));

  await page.goBack();
  await expect(page.getByTestId("trace-list")).toBeVisible();
  await expect(page).toHaveURL(/\/traces$/);
});

test("keeps the trace in the path and returns to the list", async ({ page }) => {
  await page.goto(`/traces/${CHECKOUT_TRACE_ID}`);

  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(page.getByTestId("span-row")).toHaveCount(3);

  await page.reload();
  await expect(page.getByTestId("waterfall")).toBeVisible();

  await page.getByRole("button", { name: "← All traces" }).click();
  await expect(page.getByTestId("trace-list")).toBeVisible();
  await expect(page).toHaveURL(/\/traces$/);
});

test("selects the first error span and shows SQL and stack traces", async ({ page }) => {
  await page.goto(`/traces/${CHECKOUT_TRACE_ID}`);

  const detail = page.getByTestId("span-detail");
  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(page.getByTestId("span-slow-badge")).toHaveCount(1);
  await expect(page.getByTestId("span-status")).toHaveText("Error");
  await expect(detail).toContainText("PaymentError");
  await expect(
    page.getByTestId("span-row").filter({ hasText: "POST payments" }),
  ).toHaveAttribute("aria-pressed", "true");

  await page.getByTestId("span-row").filter({ hasText: "SELECT carts" }).click();
  await expect(detail).toContainText("Duration");
  await expect(detail).toContainText("60.0 ms");
  await expect(detail.getByTestId("span-sql")).toHaveText(
    "SELECT * FROM carts WHERE id = ?",
  );

  await page.getByTestId("span-row").filter({ hasText: "POST payments" }).click();
  await expect(detail).toContainText("PaymentError");
  await expect(detail).toContainText("card declined");
  await expect(detail).toContainText("payment.rb:42");
  await expect(detail.getByTestId("span-links")).toContainText("b".repeat(32));
  await expect(detail.getByTestId("span-links").getByRole("link")).toHaveAttribute(
    "href",
    `/traces/${"b".repeat(32)}`,
  );
});

test("reads the trace list on a narrow screen", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/traces");
  await expect(page.getByTestId("trace-row").first()).toBeVisible();

  const hasHorizontalOverflow = await page.evaluate(
    () => document.documentElement.scrollWidth > window.innerWidth,
  );
  expect(hasHorizontalOverflow).toBe(false);
});

test("explains the framework boundary and source", async ({ page }) => {
  await page.goto("/about");
  await expect(page.getByRole("heading", { name: "About Trail" })).toBeVisible();
  await expect(page.getByText(/public demo for snails, not an APM/)).toBeVisible();
  await expect(
    page.getByRole("link", { name: "snails-rb/trail-demo" }),
  ).toHaveAttribute("href", "https://github.com/snails-rb/trail-demo");
  await expect(
    page.getByRole("link", { name: "Tracing manual" }),
  ).toHaveAttribute("href", "https://snails-rb.org/manual/tracing/");
});

test("asks a suggested question and opens the trace of the answer", async ({ page }) => {
  await page.goto("/");
  await expect(page).toHaveURL(/\/logs$/);
  await expect(page.getByTestId("log-workspace")).toBeVisible();

  const logStream = page.getByTestId("log-stream");
  await expect(logStream).toBeVisible();
  await expect(logStream.getByTestId("log-line").first()).toBeVisible();
  await expect(logStream).toContainText("http.request.method=GET");
  await expect(logStream).toContainText("snails.duration_ms=");

  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");
  await expect(page.getByTestId("chat-trace-card")).toBeVisible();
  await expect(page.getByTestId("chat-trace-link")).toBeVisible();
  await expect(
    logStream.locator('[data-testid="log-line"][data-cited="true"]').first(),
  ).toBeVisible();

  // The app delivers its own trace asynchronously; give the ingest and store
  // a moment before opening the detail.
  await page.waitForTimeout(2_000);
  await page.getByTestId("chat-trace-link").click();

  await expect(page).toHaveURL(/\/traces\/[0-9a-f]{32}$/);
  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(
    page.getByTestId("span-row").filter({ hasText: "internal.query" }),
  ).toBeVisible();
});

test("keeps the chat thread when the browser goes back from the answer trace", async ({
  page,
}) => {
  // The question and answer should still be visible after the visitor opens the
  // analysis trace and returns with the browser back button.
  await page.goto("/logs");
  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");

  // The app delivers its own trace asynchronously; give the ingest and store
  // a moment before opening the detail.
  await page.waitForTimeout(2_000);
  await page.getByTestId("chat-trace-link").click();
  await expect(page).toHaveURL(/\/traces\/[0-9a-f]{32}$/);
  await expect(page.getByTestId("waterfall")).toBeVisible();

  await page.goBack();
  await expect(page).toHaveURL(/\/logs$/);
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");
  await expect(page.getByTestId("chat-trace-card")).toBeVisible();
});

test("starts a new conversation when the logs page reloads", async ({ page }) => {
  // A reload clears the page's in-memory chat state; the visitor should see the
  // empty state instead of the previous answer.
  await page.goto("/logs");
  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");

  await page.reload();
  await expect(page.getByTestId("suggested-question").first()).toBeEnabled();
  await expect(page.getByTestId("chat-answer")).toHaveCount(0);
});

test("sends a multi-line prompt from the chat composer", async ({ page }) => {
  await page.goto("/logs");
  const input = page.getByTestId("chat-input");
  await expect(input).toHaveAttribute("rows", "3");
  expect(await input.evaluate((element) => element.tagName)).toBe("TEXTAREA");

  await input.fill("Which job failed?\nWhy did it fail?");
  await expect(input).toHaveValue("Which job failed?\nWhy did it fail?");
  await page.getByTestId("chat-send").click();
  await expect(page.getByTestId("chat-answer")).toContainText("failed");
});

test("opens the request trace from a log row", async ({ page }) => {
  await page.goto("/logs");
  await expect(page.getByTestId("log-workspace")).toBeVisible();

  const logStream = page.getByTestId("log-stream");
  const chatLog = logStream
    .getByTestId("log-line")
    .filter({ hasText: "url.path=/v1/chat/conversations" })
    .last();
  await expect(chatLog).toBeVisible();
  await expect(chatLog.getByTestId("log-trace-link")).toBeVisible();

  // The app delivers its own trace asynchronously; give the request row's
  // trace a moment to arrive.
  await page.waitForTimeout(2_000);
  await chatLog.getByTestId("log-trace-link").click();

  await expect(page).toHaveURL(/\/traces\/[0-9a-f]{32}$/);
  await expect(page.getByTestId("waterfall")).toBeVisible();
});

test("highlights new log rows briefly", async ({ page }) => {
  // The initial stream should load without a flash; a real new row should
  // highlight for a short time and then return to the normal row background.
  await page.goto("/logs");
  await expect(page.getByTestId("log-line").first()).toBeVisible();
  const highlighted = page.locator('[data-testid="log-line"][data-new="true"]');
  await expect(highlighted).toHaveCount(0);

  await page.evaluate(async (appUrl) => {
    const response = await fetch(`${appUrl}/demo/traffic`, {
      method: "POST",
      credentials: "include",
    });
    if (!response.ok) {
      throw new Error(`demo traffic failed: ${response.status}`);
    }
  }, APP_URL);

  await expect(highlighted.first()).toBeVisible();
  await expect(highlighted).toHaveCount(0);
});

test("puts the demo banner above the header and the logs in the wider column", async ({
  page,
}) => {
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("/logs");

  const banner = page.getByTestId("demo-banner");
  const header = page.getByTestId("app-header");
  const logStream = page.getByTestId("log-stream");
  const chatPanel = page.getByTestId("chat-panel");
  await expect(banner).toBeVisible();
  await expect(logStream).toBeVisible();
  await expect(chatPanel).toBeVisible();

  const [bannerBox, headerBox, logBox, chatBox] = await Promise.all([
    banner.boundingBox(),
    header.boundingBox(),
    logStream.boundingBox(),
    chatPanel.boundingBox(),
  ]);
  if (
    bannerBox === null ||
    headerBox === null ||
    logBox === null ||
    chatBox === null
  ) {
    throw new Error("The logs page did not lay out the banner, header, and panels.");
  }

  expect(bannerBox.y).toBeLessThan(headerBox.y);
  expect(logBox.width).toBeGreaterThan(chatBox.width);
});
