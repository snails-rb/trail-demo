import { test, expect } from "@playwright/test";
import fs from "node:fs";
import path from "node:path";

// Manual asset capture for the public demo pages: run with
// `CAPTURE_DEMO=1 npx playwright test e2e/capture.spec.ts` from web/.
// It is skipped in the normal suite because asking a question writes a
// chat trace into the shared test server, which other cases count.
//
// Three tests keep the artifacts apart:
// - "capture demo video" records the desktop flow at 1x. A 2x context
//   makes Playwright write letterboxed video frames, so the recording
//   stays at the CSS viewport size.
// - "capture desktop stills" replays the same flow in a 2x context for
//   crisp screenshots at the 1440px layout width.
// - "capture mobile asset" shoots the mobile layout in a 2x context.
const capturesDir = path.join(path.dirname(new URL(import.meta.url).pathname), "captures");

test.use({
  viewport: { width: 1440, height: 900 },
  video: { mode: "on", size: { width: 1440, height: 900 } },
});

test("capture demo video", async ({ page }) => {
  test.skip(!process.env.CAPTURE_DEMO, "manual capture; run with CAPTURE_DEMO=1");
  test.setTimeout(180_000);
  fs.mkdirSync(capturesDir, { recursive: true });

  await page.goto("/");
  await expect(page).toHaveURL(/\/logs$/);
  await expect(page.getByTestId("log-workspace")).toBeVisible();
  await expect(page.getByTestId("log-stream").getByTestId("log-line").first()).toBeVisible();
  await page.waitForTimeout(2_000);

  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");
  await expect(page.getByTestId("chat-trace-card")).toBeVisible();
  await expect(page.getByTestId("chat-trace-link")).toBeVisible();

  await page.waitForTimeout(2_000);
  await page.getByTestId("chat-trace-link").click();
  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(
    page.getByTestId("span-row").filter({ hasText: "internal.query" }),
  ).toBeVisible();
  await page.waitForTimeout(1_000);

  const video = page.video();
  await page.close();
  if (video) {
    const videoPath = await video.path();
    fs.copyFileSync(videoPath, path.join(capturesDir, "demo-flow.webm"));
    console.log(`CAPTURE_VIDEO=${videoPath}`);
  }
});

test("capture desktop stills", async ({ browser }) => {
  test.skip(!process.env.CAPTURE_DEMO, "manual capture; run with CAPTURE_DEMO=1");
  test.setTimeout(180_000);
  fs.mkdirSync(capturesDir, { recursive: true });

  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    deviceScaleFactor: 2,
  });
  const page = await context.newPage();
  await page.goto("http://127.0.0.1:5173/");
  await expect(page).toHaveURL(/\/logs$/);
  await expect(page.getByTestId("log-workspace")).toBeVisible();
  await expect(page.getByTestId("log-stream").getByTestId("log-line").first()).toBeVisible();
  await page.waitForTimeout(2_000);
  await page.screenshot({ path: path.join(capturesDir, "logs-desktop.png") });

  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");
  await expect(page.getByTestId("chat-trace-card")).toBeVisible();
  await expect(page.getByTestId("chat-trace-link")).toBeVisible();
  await page.screenshot({ path: path.join(capturesDir, "logs-answered-desktop.png") });

  await page.waitForTimeout(2_000);
  await page.getByTestId("chat-trace-link").click();
  await expect(page.getByTestId("waterfall")).toBeVisible();
  await expect(
    page.getByTestId("span-row").filter({ hasText: "internal.query" }),
  ).toBeVisible();
  await page.screenshot({ path: path.join(capturesDir, "trace-detail-desktop.png") });

  await context.close();
});

test("capture light still", async ({ browser }) => {
  test.skip(!process.env.CAPTURE_DEMO, "manual capture; run with CAPTURE_DEMO=1");
  test.setTimeout(180_000);
  fs.mkdirSync(capturesDir, { recursive: true });

  const context = await browser.newContext({
    viewport: { width: 1440, height: 900 },
    deviceScaleFactor: 2,
  });
  await context.addInitScript(() => localStorage.setItem("trail-theme", "light"));
  const page = await context.newPage();
  await page.goto("http://127.0.0.1:5173/");
  await expect(page.getByTestId("log-workspace")).toBeVisible();
  await expect(page.getByTestId("log-stream").getByTestId("log-line").first()).toBeVisible();
  await page.waitForTimeout(2_000);

  await page.getByTestId("suggested-question").first().click();
  await expect(page.getByTestId("chat-answer")).toContainText("last 10 minutes");
  await expect(page.getByTestId("chat-sql")).toContainText("SELECT");
  await expect(page.getByTestId("chat-trace-card")).toBeVisible();
  await expect(page.getByTestId("chat-trace-link")).toBeVisible();
  await page.screenshot({ path: path.join(capturesDir, "logs-answered-light.png") });

  await context.close();
});

test("capture mobile asset", async ({ browser }) => {
  test.skip(!process.env.CAPTURE_DEMO, "manual capture; run with CAPTURE_DEMO=1");
  fs.mkdirSync(capturesDir, { recursive: true });

  const context = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 2,
  });
  const page = await context.newPage();
  await page.goto("http://127.0.0.1:5173/logs");
  await expect(page.getByTestId("log-workspace")).toBeVisible();
  await expect(page.getByTestId("log-stream").getByTestId("log-line").first()).toBeVisible();
  await page.waitForTimeout(1_500);
  await page.screenshot({ path: path.join(capturesDir, "logs-mobile.png") });
  await context.close();
});
