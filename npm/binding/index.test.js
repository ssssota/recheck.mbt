import assert from "node:assert/strict";
import test from "node:test";
import { check } from "@ssssota/recheck";

test("preserves UTF-16 source and offsets across the Wasm GC boundary", () => {
  for (const flags of ["", "u", "v"]) {
    for (const prefix of ["日", "😀", "e\u0301", "\ud800"]) {
      const source = `^${prefix}.*a.*a$`;
      const report = check(source, flags);
      assert.equal(report.source, source);
      assert.equal(report.status, "vulnerable");
      const hot = report.hotspot.find((spot) => spot.temperature === "hot");
      assert.equal(hot.start, 1 + prefix.length);
      assert.equal(source.slice(hot.start, hot.end), ".");
    }
  }
});

test("returns the MoonBit diagnostics as JS objects", () => {
  assert.equal(check("^abc$").status, "safe");
  const report = check("^.*a.*a$", "s");
  assert.equal(report.status, "vulnerable");
  assert.equal(report.complexity.degree, 2);
  assert.deepEqual(report.hotspot[0], { start: 1, end: 2, temperature: "hot" });
  assert.equal(check("^(Σ|ς)*$", "iu").complexity.type, "exponential");
  assert.equal(check("[", "v").error.kind, "invalid");
  assert.equal(check("a{61}").error.kind, "unsupported");
  assert.throws(() => check(/a/), TypeError);
});
