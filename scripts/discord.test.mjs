// The #sgd Discord messages for flyer alerts (scripts/discord.mjs). Run: node --test scripts/*.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { alertMessage, resolvedMessage, postToDiscord } from "./discord.mjs";

// Shaped like the alerts watch-flyers.mjs saved on the flyer-watch branch.
const overdue = {
  store: "smith-brothers", kind: "overdue",
  title: "Smith Brothers Farms: sale ended Nov 13, no new flyer read",
  body: "The sale on the site ended Nov 13 and no newer flyer has been read in. The page shows: 11/14 - 11/27.",
};

test("an alert names its kind and links the store, issue and run", () => {
  const m = alertMessage(overdue, { issueUrl: "https://github.com/kyle-pace/seattle-grocery-deals/issues/60", runUrl: "https://github.com/x/actions/runs/1" });
  assert.match(m, /^\*\*Flyer overdue: Smith Brothers Farms/);
  assert.match(m, /<https:\/\/seattlegrocery\.deals\/stores\/smith-brothers\/>/);
  assert.match(m, /Issue: <https:\/\/github\.com\/kyle-pace\/seattle-grocery-deals\/issues\/60>/);
  assert.match(m, /Run: </);
});

test("a repeat report says so, and missing links are left out", () => {
  const m = alertMessage({ ...overdue, kind: "reported", title: "PCC: someone says the flyer status is wrong" }, { again: true });
  assert.match(m, /^\*\*Another report: PCC/);
  assert.doesNotMatch(m, /Issue:|Run:/);
});

test("a broken alert with an unknown kind and a huge body still fits in one Discord message", () => {
  const m = alertMessage({ store: "x", kind: "mystery", title: "X", body: "a".repeat(5000) });
  assert.match(m, /^\*\*Flyer alert: X/);
  assert.ok(m.length <= 2000);
});

test("a fix is one short line", () => {
  assert.equal(resolvedMessage(overdue), "Fixed: Smith Brothers Farms: sale ended Nov 13, no new flyer read");
});

test("without a webhook URL nothing is sent and nothing throws", async () => {
  assert.equal(await postToDiscord("hi", { url: "" }), false);
  assert.equal(await postToDiscord("hi", { url: "", dryRun: true }), true);
});

test("a failing webhook returns false instead of throwing", async () => {
  assert.equal(await postToDiscord("hi", { url: "http://127.0.0.1:9/nope" }), false);
});
