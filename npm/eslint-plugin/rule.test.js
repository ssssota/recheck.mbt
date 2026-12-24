import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import test from "node:test";
import { Linter } from "eslint";
import plugin from "@ssssota/eslint-plugin-recheck";

const cases = new URL("./fixtures/cases.js", import.meta.url);
const expected = [
  [1, "Potential ReDoS: 2nd degree polynomial time complexity."],
  [2, "Potential ReDoS: exponential time complexity."],
  [3, "Potential ReDoS: 2nd degree polynomial time complexity."],
];

test("ESLint recommended flat config", () => {
  const messages = new Linter().verify(readFileSync(cases, "utf8"), plugin.configs.recommended);
  for (const message of messages) assert.equal(message.ruleId, "recheck/no-redos");
  assert.deepEqual(messages.map(({ line, message }) => [line, message]), expected);
});

test("Oxlint loads the /oxlint export and reports the same diagnostics", () => {
  const result = spawnSync(process.execPath, [
    "node_modules/oxlint/bin/oxlint", "-c", "fixtures/config.json",
    "-f", "json", "fixtures/cases.js",
  ], { cwd: new URL(".", import.meta.url), encoding: "utf8" });
  assert.equal(result.status, 1, result.stderr || result.stdout);
  const { diagnostics } = JSON.parse(result.stdout);
  for (const diagnostic of diagnostics) assert.equal(diagnostic.code, "recheck(no-redos)");
  assert.deepEqual(diagnostics.map(({ labels, message }) => [labels[0].span.line, message]), expected);
});
