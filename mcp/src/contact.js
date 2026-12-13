// "Get in touch": the contact form on the site (/contact/) and, later, in the app. A message
// lands here at POST /contact and becomes a request in Kyle's Jira Service Management, in the
// Seattle Grocery Deals space (src/jira.js). Modeled on Recipe Aha's contact form (2026-12-12).
//
// What a message may carry, all optional but `kind`:
//   kind     one of KINDS
//   note     what the person wrote, up to MAX_NOTE characters
//   email    an address to write back to, only when they gave one
//   store    a store id from the feed ("hmart"), when the message is about one store
//   deal     { item, price, store } when it's about one deal
//   page     the path they were on ("/stores/hmart/"), never a full address
//   app      { version, build, device, os } when it comes from the iPhone or iPad app
//   website  a field people never see; anything in it means a bot filled the form
//
// What the message says goes to Jira and nowhere else: this Worker logs only a status and a
// short reason. Two rate limits (wrangler.jsonc) keep it from flooding the queue.

import { fileRequest } from "./jira.js";

// The menu, in order, in the person's own words.
export const KINDS = {
  feedback: "Share feedback or an idea",
  broken: "Report a bug or something not working",
  price: "Report a wrong price or deal",
  store: "Suggest a store, market or shop",
  owner: "I run a store listed here",
  other: "Something else",
};

// The request type each kind files as, by its name in the SGD space. A name Jira doesn't have
// files as "Submit a request or incident" (src/jira.js), so nothing is lost.
export const REQUEST_TYPES = {
  feedback: "Share feedback",
  broken: "Report a bug",
  price: "Report a wrong price",
  store: "Suggest a store",
  owner: "Store owner request",
  other: "Submit a request or incident",
};

// A label on every request, so a queue can sort them even before the request types exist.
export const LABELS = { feedback: "feedback", broken: "bug", price: "wrong-price", store: "store-suggestion", owner: "store-owner", other: "other" };

// Kinds that need words: there's nothing to go on otherwise.
export const NEEDS_NOTE = new Set(["feedback", "broken", "store", "owner", "other"]);

export const MAX_NOTE = 2000;
const MAX_FIELD = 300;
export const CONTACT_PATHS = new Set(["/contact"]);
const ORIGINS = ["https://seattlegrocery.deals", "http://localhost:8080", "http://127.0.0.1:8080"];
const FALLBACK = "Sending isn't working right now. Please email hello@seattlegrocery.deals instead.";

const text = (v, max = MAX_FIELD) => typeof v === "string"
  ? v.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "").trim().slice(0, max)
  : typeof v === "number" && Number.isFinite(v) ? String(v) : "";
const line = (v, max) => text(v, max).replace(/\s+/g, " ");

export function cleanEmail(v) {
  const e = line(v, 254).toLowerCase();
  return /^[^\s@<>()",;:]+@[^\s@<>()",;:]+\.[a-z]{2,}$/.test(e) ? e : "";
}

export function cleanPage(v) {
  const p = line(v, 200);
  if (!p.startsWith("/") || p.startsWith("//")) return "";
  return p.split(/[?#]/)[0];
}

const cleanId = (v) => { const s = line(v, 40); return /^[a-z0-9-]+$/.test(s) ? s : ""; };

/** Check and tidy what was sent. Returns { message }, { bot: true } or { error, status }. */
export function readMessage(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) return { status: 400, error: "Send JSON like {\"kind\": \"feedback\", \"note\": \"...\"}." };
  if (text(body.website)) return { bot: true };
  const kind = line(body.kind, 20);
  if (!Object.hasOwn(KINDS, kind)) return { status: 400, error: `kind must be one of: ${Object.keys(KINDS).join(", ")}` };
  const deal = body.deal && typeof body.deal === "object" ? body.deal : {};
  const app = body.app && typeof body.app === "object" ? body.app : null;
  const message = {
    kind,
    note: text(body.note, MAX_NOTE),
    email: cleanEmail(body.email),
    store: cleanId(body.store),
    deal: { item: line(deal.item, 200), price: line(deal.price, 60), store: cleanId(deal.store) },
    page: cleanPage(body.page),
    app: app ? { version: line(app.version, 20), build: line(app.build, 20), device: line(app.device, 60), os: line(app.os, 40) } : null,
  };
  if (NEEDS_NOTE.has(kind) && !message.note) return { status: 400, error: "Write a few words in your message." };
  if (kind === "price" && !message.note && !message.deal.item) return { status: 400, error: "Say which deal looks wrong." };
  return { message };
}

const SHORT = { feedback: "Feedback", broken: "Bug", price: "Wrong price", store: "Store suggestion", owner: "Store owner", other: "Message" };

/** The ticket's one-line summary, at most 120 characters. */
export function summaryFor(m) {
  const what = m.deal.item || m.note.split("\n")[0] || m.store || m.page || KINDS[m.kind];
  const s = `${SHORT[m.kind]}: ${line(what, 200)} (${m.app ? "App" : "Website"})`;
  return s.length > 120 ? `${s.slice(0, 117)}…` : s;
}

/** The ticket's details, as plain text: what they wrote first, then what the page added. */
export function descriptionFor(m, { site = "https://seattlegrocery.deals", today = new Date().toISOString().slice(0, 10) } = {}) {
  const out = [`Kind: ${KINDS[m.kind]}`, "", "What they wrote:", m.note || "(nothing)", ""];
  if (m.deal.item) out.push(`Deal: ${m.deal.item}${m.deal.price ? `, ${m.deal.price}` : ""}${m.deal.store ? ` at ${m.deal.store}` : ""}`);
  const store = m.store || m.deal.store;
  if (store) out.push(`Store page: ${site}/stores/${store}/`);
  if (m.page) out.push(`Page: ${site}${m.page}`);
  if (m.app) {
    const a = m.app;
    out.push(`From: the app${a.version ? ` ${a.version}${a.build ? ` (${a.build})` : ""}` : ""}${a.device ? ` on ${a.device}` : ""}${a.os ? `, ${a.os}` : ""}`);
  } else out.push("From: the website");
  out.push(`Sent: ${today}`);
  out.push(m.email ? `Reply to: ${m.email}` : "No email given, so there is no one to reply to.");
  return out.join("\n");
}

function cors(request) {
  const origin = request.headers.get("origin") ?? "";
  return {
    "access-control-allow-origin": ORIGINS.includes(origin) ? origin : ORIGINS[0],
    "access-control-allow-methods": "POST, OPTIONS",
    "access-control-allow-headers": "content-type",
    "access-control-max-age": "86400",
    vary: "origin",
  };
}

const reply = (request, status, value) => new Response(value === undefined ? null : JSON.stringify(value), {
  status,
  headers: { ...cors(request), ...(value === undefined ? {} : { "content-type": "application/json; charset=utf-8" }), "cache-control": "no-store" },
});
const note = (status, reason) => console.warn(`contact ${status} ${reason}`);

// A short key for the per-visitor rate limit, made from the address and kept only in memory.
async function visitorKey(ip) {
  const bytes = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(`sgd-contact:${ip}`)));
  return [...bytes.slice(0, 8)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

export async function handleContact(request, env, { fetcher = fetch } = {}) {
  if (request.method === "OPTIONS") return reply(request, 204);
  if (request.method !== "POST") return reply(request, 405, { about: "POST a message: see https://seattlegrocery.deals/contact/" });

  let body;
  try {
    const raw = await request.text();
    if (raw.length > 8192) return reply(request, 413, { error: "That message is too long." });
    body = JSON.parse(raw);
  } catch {
    return reply(request, 400, { error: "Send JSON like {\"kind\": \"feedback\", \"note\": \"...\"}." });
  }
  const read = readMessage(body);
  if (read.bot) return reply(request, 200, { ok: true });
  if (!read.message) return reply(request, read.status ?? 400, { error: read.error });

  // With no token or no rate limiter, the form is off: it never runs unguarded.
  if (!env?.JIRA_EMAIL || !env?.JIRA_API_TOKEN) return (note(503, "no_key"), reply(request, 503, { error: FALLBACK, reason: "off" }));
  if (!env?.CONTACT_PER_VISITOR || !env?.CONTACT_EVERYONE) return (note(503, "no_limiter"), reply(request, 503, { error: FALLBACK, reason: "off" }));
  try {
    const visitor = await visitorKey(request.headers.get("cf-connecting-ip") || "unknown");
    if (!(await env.CONTACT_PER_VISITOR.limit({ key: visitor })).success) return reply(request, 429, { error: "That's a lot of messages at once. Try again in a minute.", reason: "busy" });
    if (!(await env.CONTACT_EVERYONE.limit({ key: "everyone" })).success) return reply(request, 429, { error: "Lots of messages are coming in. Try again in a minute.", reason: "busy" });
  } catch {
    return (note(503, "limiter_failed"), reply(request, 503, { error: FALLBACK, reason: "off" }));
  }

  const m = read.message;
  const filed = await fileRequest(
    { summary: summaryFor(m), description: descriptionFor(m), email: m.email, requestType: REQUEST_TYPES[m.kind], label: LABELS[m.kind] },
    { email: env.JIRA_EMAIL, token: env.JIRA_API_TOKEN, fetcher },
  );
  if (!filed.ok) return (note(502, filed.reason), reply(request, 502, { error: FALLBACK, reason: "error" }));
  return reply(request, 200, { ok: true });
}
