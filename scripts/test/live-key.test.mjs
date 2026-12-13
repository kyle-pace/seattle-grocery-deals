// The flyer watcher's "did the update land?" key (scripts/live-key.mjs), checked against a saved
// real update that changed only the items. Run: node --test scripts/test/*.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { liveKey } from "../live-key.mjs";

const sample = JSON.parse(readFileSync(new URL("./fixtures/central-coop-produce-turnover.json", import.meta.url), "utf8"));

test("an update that changes only the items counts as landed", () => {
  // Same flyer dates and links before and after; only the produce sale's items changed.
  assert.deepEqual(sample.before.flyers, sample.after.flyers);
  assert.notEqual(liveKey(sample.before, "central-coop"), liveKey(sample.after, "central-coop"));
});

test("nothing changed means the same key", () => {
  assert.equal(liveKey(sample.after, "central-coop"), liveKey(structuredClone(sample.after), "central-coop"));
});

test("a store missing from the week, or a week with no items, doesn't throw", () => {
  assert.equal(liveKey(sample.after, "nowhere"), "");
  assert.equal(liveKey({ flyers: sample.after.flyers }, "central-coop").startsWith("2026-12-02|"), true);
  assert.equal(liveKey({}, "central-coop"), "");
});
