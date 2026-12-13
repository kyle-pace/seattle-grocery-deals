import test from "node:test";
import assert from "node:assert/strict";
import { fingerprint, problemWith, checkLive, stillUp } from "./check-live.mjs";

const page = fingerprint(Buffer.from("<!doctype html><title>Seattle Grocery Deals</title></html>"));
const empty = fingerprint(Buffer.alloc(0));

test("a page that matches the build has no problem", () => {
  assert.equal(problemWith("/", page, { status: 200, ...page }), null);
});

test("the 2026-12-13 outage: a 200 with an empty body is caught", () => {
  assert.match(problemWith("/", page, { status: 200, ...empty }), /empty file/);
});

test("a page from an older deploy, an error status and a failed load are each caught", () => {
  const old = fingerprint(Buffer.from("<!doctype html>older</html>"));
  assert.match(problemWith("/", page, { status: 200, ...old }), /doesn't match/);
  assert.match(problemWith("/", page, { status: 404, ...page }), /HTTP 404/);
  assert.match(problemWith("/", page, { error: "timeout" }), /couldn't load/);
});

test("a page that's still the old one is retried until the new deploy shows up", async () => {
  let calls = 0;
  const load = async () => (++calls < 3 ? { status: 200, ...empty } : { status: 200, ...page });
  const left = await checkLive({ "/": page }, { waitSeconds: 100, everySeconds: 1, load, sleep: async () => {} });
  assert.deepEqual(left, []);
  assert.equal(calls, 3);
});

test("a page that never comes right is reported once time runs out", async () => {
  const load = async () => ({ status: 200, ...empty });
  const left = await checkLive({ "/": page, "/about/": page }, { waitSeconds: 0, everySeconds: 1, load, sleep: async () => {} });
  assert.equal(left.length, 2);
});

test("after a failed deploy, an older page still counts as up, but an empty one doesn't", () => {
  const old = fingerprint(Buffer.from("<!doctype html>older</html>"));
  assert.equal(stillUp("/", { status: 200, ...old }), null);
  assert.match(stillUp("/", { status: 200, ...empty }), /empty file/);
  assert.match(stillUp("/", { status: 503, ...old }), /HTTP 503/);
});
