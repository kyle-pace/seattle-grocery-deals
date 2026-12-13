// The flyer watcher (scripts/watch-flyers.mjs) spots a new flyer when a store's `watch.text`
// pattern in config/stores.json finds a different date line on its page. When a store rewords
// that line, the pattern finds nothing and the store goes quiet until a Flyer alert says so.
// These samples are cut from the real pages, so a pattern change is checked against what the
// store actually printed. Run: node --test scripts/*.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

const cfg = JSON.parse(readFileSync(new URL("../config/stores.json", import.meta.url), "utf8"));
const stores = Array.isArray(cfg) ? cfg : cfg.stores;
const watchOf = (id) => stores.find((s) => s.id === id)?.watch;

// The same matching watch-flyers.mjs does on a page's text.
const found = (w, text) => [...new Set((text.match(new RegExp(w.text, "gi")) ?? []).map((m) => m.replace(/\s+/g, " ").trim()))];

test("Smith Brothers: the date line is found however the page words it", () => {
  const w = watchOf("smith-brothers");
  assert.ok(w?.text, "smith-brothers has a watch.text pattern");
  // Saved from smithbrothersfarms.com/on-special on 2026-12-13, after the wording changed.
  const dec = "Weekly Savings Enjoy these discounts 12/14 - 12/24 Organic Mixed Medley Potatoes - 1.5 lbs $4.49";
  assert.deepEqual(found(w, dec), ["Enjoy these discounts 12/14 - 12/24"]);
  // The two older wordings still match.
  assert.deepEqual(found(w, "Enjoy these deals 11/14 - 11/27 Iceberg Lettuce"), ["Enjoy these deals 11/14 - 11/27"]);
  assert.deepEqual(found(w, "Enjoy these deals 10/17 to 10/30"), ["Enjoy these deals 10/17 to 10/30"]);
});

test("a page with no date line matches nothing, so the watcher reports it", () => {
  const w = watchOf("smith-brothers");
  assert.deepEqual(found(w, "Weekly Savings Organic Carrots - 2 lbs $4.49 Sign in to see your deals"), []);
});

test("every watch pattern is a working regular expression", () => {
  for (const s of stores) {
    for (const key of ["text", "match"]) {
      const p = s.watch?.[key];
      if (p) assert.doesNotThrow(() => new RegExp(p, "gi"), `${s.id}: watch.${key}`);
    }
  }
});
