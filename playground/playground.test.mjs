import assert from "node:assert/strict";
import test from "node:test";
import { chromium } from "playwright-core";
import { preview } from "vite";

test("analyze, edit, and recover on mobile", async t => {
  const server = await preview({
    configFile: false,
    base: process.env.PAGES_BASE_PATH || "/",
    build: { outDir: "dist/client" },
    preview: { host: "127.0.0.1", port: 4173 },
  });
  t.after(() => server.close());
  const browser = await chromium.launch({ channel: "chrome" });
  t.after(() => browser.close());
  const page = await browser.newPage();
  page.setDefaultTimeout(6000);
  page.on("pageerror", error => console.error(error.message));
  page.on("console", message => {
    if (message.type() === "error") console.error(message.text());
  });
  await page.goto(server.resolvedUrls.local[0]);
  const hot = page.locator('code mark[title^="hot "]').first();
  assert.equal(await hot.evaluate(el => getComputedStyle(el).backgroundColor), "rgb(255, 181, 172)");
  await page.getByRole("button", { name: "多項式時間" }).click();
  await page.locator('code mark[title^="warm "]').first().waitFor();
  await page.setViewportSize({ width: 360, height: 760 });
  await page.getByLabel("正規表現").fill("[");
  await page.getByText("構文エラー").waitFor();
  await page.getByRole("button", { name: "線形時間" }).click();
  await page.getByText("✓ 安全").waitFor();
  await page.locator("summary").click();
  assert.equal(JSON.parse(await page.locator("pre").innerText()).status, "safe");
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
});
