// Checks for "Get in touch" (src/contact.js and src/jira.js), against a stand-in for Jira's
// REST API shaped like its real answers (the servicedesk, requesttype and request calls).
import { test, beforeEach } from "node:test";
import assert from "node:assert/strict";
import { handleContact, readMessage, summaryFor, descriptionFor } from "../src/contact.js";
import { forgetDesk } from "../src/jira.js";

beforeEach(() => forgetDesk());

const allow = { limit: async () => ({ success: true }) };
const deny = { limit: async () => ({ success: false }) };
const env = (extra = {}) => ({ JIRA_EMAIL: "bot@example.com", JIRA_API_TOKEN: "t", CONTACT_PER_VISITOR: allow, CONTACT_EVERYONE: allow, ...extra });
const post = (body, origin = "https://seattlegrocery.deals") => new Request("https://mcp.seattlegrocery.deals/contact", {
  method: "POST", headers: { origin, "content-type": "application/json" }, body: typeof body === "string" ? body : JSON.stringify(body),
});

// Jira as it answers: two service desks (Recipe Aha's and this one), this one's request types.
function fakeJira({ types = [{ id: "41", name: "Share feedback" }, { id: "40", name: "Submit a request or incident" }], requestStatus = 201, desks = true } = {}) {
  const calls = [];
  const fetcher = async (url, init) => {
    const u = new URL(url);
    const body = init.body ? JSON.parse(init.body) : null;
    calls.push({ path: u.pathname + u.search, method: init.method, body });
    const json = (status, data) => new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });
    if (u.pathname === "/rest/servicedeskapi/servicedesk") {
      return json(200, { values: desks ? [{ id: "1", projectKey: "AHA" }, { id: "2", projectKey: "SGD" }] : [{ id: "1", projectKey: "AHA" }] });
    }
    if (u.pathname === "/rest/servicedeskapi/servicedesk/2/requesttype") return json(200, { values: types });
    if (u.pathname === "/rest/servicedeskapi/customer" && init.method === "POST") return json(201, { accountId: "cust-1" });
    if (u.pathname === "/rest/servicedeskapi/servicedesk/2/customer") return json(204, {});
    if (u.pathname === "/rest/servicedeskapi/request") return json(requestStatus, requestStatus < 300 ? { issueKey: "SGD-1" } : { errorMessage: "no" });
    if (u.pathname.startsWith("/rest/api/3/issue/")) return new Response(null, { status: 204 });
    return json(404, {});
  };
  return { fetcher, calls };
}

test("feedback files in the SGD space, as its request type, with its label", async () => {
  const jira = fakeJira();
  const r = await handleContact(post({ kind: "feedback", note: "Love the map", page: "/map/?x=1" }), env(), { fetcher: jira.fetcher });
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("access-control-allow-origin"), "https://seattlegrocery.deals");
  const filed = jira.calls.find((c) => c.path === "/rest/servicedeskapi/request");
  assert.equal(filed.body.serviceDeskId, "2");
  assert.equal(filed.body.requestTypeId, "41");
  assert.match(filed.body.requestFieldValues.summary, /^Feedback: Love the map \(Website\)$/);
  assert.match(filed.body.requestFieldValues.description, /Page: https:\/\/seattlegrocery.deals\/map\/\n/);
  assert.ok(jira.calls.some((c) => c.path === "/rest/api/3/issue/SGD-1" && c.body.update.labels[0].add === "feedback"));
});

test("a kind with no request type of its name files as the general one", async () => {
  const jira = fakeJira();
  await handleContact(post({ kind: "price", deal: { item: "Napa cabbage", price: "$0.69/lb", store: "hmart" } }), env(), { fetcher: jira.fetcher });
  assert.equal(jira.calls.find((c) => c.path === "/rest/servicedeskapi/request").body.requestTypeId, "40");
});

test("an email makes the person a customer, so replies reach them", async () => {
  const jira = fakeJira();
  await handleContact(post({ kind: "store", note: "Add Mekong Market", email: "Someone@Example.com " }), env(), { fetcher: jira.fetcher });
  const filed = jira.calls.find((c) => c.path === "/rest/servicedeskapi/request");
  assert.equal(filed.body.raiseOnBehalfOf, "cust-1");
  assert.match(filed.body.requestFieldValues.description, /Reply to: someone@example.com/);
});

test("before the SGD space exists, the form says to email instead", async () => {
  const jira = fakeJira({ desks: false });
  const r = await handleContact(post({ kind: "feedback", note: "hi" }), env(), { fetcher: jira.fetcher });
  assert.equal(r.status, 502);
  assert.match((await r.json()).error, /hello@seattlegrocery.deals/);
  assert.ok(!jira.calls.some((c) => c.path === "/rest/servicedeskapi/request"));
});

test("Jira refusing the request is a 502, not a lost message posing as sent", async () => {
  const jira = fakeJira({ requestStatus: 400 });
  assert.equal((await handleContact(post({ kind: "feedback", note: "hi" }), env(), { fetcher: jira.fetcher })).status, 502);
});

test("no secrets or no rate limiter: off, and Jira is never called", async () => {
  const jira = fakeJira();
  assert.equal((await handleContact(post({ kind: "feedback", note: "hi" }), env({ JIRA_API_TOKEN: "" }), { fetcher: jira.fetcher })).status, 503);
  assert.equal((await handleContact(post({ kind: "feedback", note: "hi" }), env({ CONTACT_EVERYONE: undefined }), { fetcher: jira.fetcher })).status, 503);
  assert.equal(jira.calls.length, 0);
});

test("over the rate limit is a 429", async () => {
  const jira = fakeJira();
  assert.equal((await handleContact(post({ kind: "feedback", note: "hi" }), env({ CONTACT_PER_VISITOR: deny }), { fetcher: jira.fetcher })).status, 429);
});

test("a bot filling the hidden field is told it worked, and nothing is filed", async () => {
  const jira = fakeJira();
  const r = await handleContact(post({ kind: "feedback", note: "buy now", website: "spam.example" }), env(), { fetcher: jira.fetcher });
  assert.equal(r.status, 200);
  assert.equal(jira.calls.length, 0);
});

test("broken input is refused with a reason", async () => {
  const jira = fakeJira();
  for (const [body, re] of [["not json", /Send JSON/], [{ kind: "nope" }, /kind must be/], [{ kind: "feedback" }, /few words/], [{ kind: "price" }, /which deal/], [[], /Send JSON/]]) {
    const r = await handleContact(post(body), env(), { fetcher: jira.fetcher });
    assert.equal(r.status, 400);
    assert.match((await r.json()).error, re);
  }
  assert.equal((await handleContact(post("x".repeat(9000)), env(), { fetcher: jira.fetcher })).status, 413);
  assert.equal(jira.calls.length, 0);
});

test("only tidy context gets through: no full addresses, no odd store ids", () => {
  const { message } = readMessage({ kind: "other", note: "  hello \u0007", page: "https://evil.example/x", store: "H Mart!", email: "not an email", app: { version: "1.0", build: "42", device: "iPhone17,1", os: "iOS 27.2" } });
  assert.equal(message.note, "hello");
  assert.equal(message.page, "");
  assert.equal(message.store, "");
  assert.equal(message.email, "");
  assert.equal(summaryFor(message), "Message: hello (App)");
  assert.match(descriptionFor(message, { today: "2026-12-13" }), /From: the app 1.0 \(42\) on iPhone17,1, iOS 27.2\nSent: 2026-12-13\nNo email given/);
});
