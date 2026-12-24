import assert from "node:assert/strict";
import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { promisify } from "node:util";

const browser = process.env.RECHECK_BROWSER;
test("browser ESM loads Wasm over HTTP and exposes a synchronous check", {
  skip: !browser && "Set RECHECK_BROWSER to a Chrome executable",
}, async (t) => {
  const server = createServer((req, res) => {
    if (req.url === "/") {
      res.setHeader("Content-Type", "text/html; charset=utf-8");
      res.end(`<!doctype html><body><script type="module">
        import { check } from "./browser.js";
        const r = check("^😀.*a.*a$", "u");
        document.body.textContent = r.status + ":" + r.hotspot.find(s => s.temperature === "hot").start;
      </script>`);
    } else if (["/browser.js", "/runtime.js", "/dist/binding.wasm"].includes(req.url)) {
      res.setHeader("Content-Type", req.url.endsWith(".js") ? "text/javascript" : "application/wasm");
      res.end(readFileSync(new URL("." + req.url, import.meta.url)));
    } else {
      res.writeHead(404).end();
    }
  });
  await new Promise(resolve => server.listen(0, "127.0.0.1", resolve));
  t.after(() => server.close());
  const profile = mkdtempSync(join(tmpdir(), "recheck-browser-"));
  t.after(() => rmSync(profile, { recursive: true, force: true, maxRetries: 5 }));
  const { stdout, stderr } = await promisify(execFile)(browser, [
    "--headless=new", "--no-first-run", "--disable-background-networking", "--disable-gpu",
    "--no-default-browser-check", "--disable-extensions",
    "--user-data-dir=" + profile, "--virtual-time-budget=5000", "--dump-dom",
    "http://127.0.0.1:" + server.address().port,
  ], { timeout: 30000, windowsHide: true });
  assert.match(stdout, /<body>vulnerable:3<\/body>/, stderr || stdout);
});
