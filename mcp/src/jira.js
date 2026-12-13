// The one file that talks to Jira: it files a "Get in touch" message (src/contact.js) as a
// request in Kyle's Jira Service Management, through its REST API. Ported from Recipe Aha's
// src/report/jira.mjs (2026-12-13), which has run since 2026-12-12.
//
// Where it goes: kylepace.atlassian.net, the Seattle Grocery Deals service space (project key
// SGD). Its service desk is found by that key, and each message's request type by name
// (REQUEST_TYPES in src/contact.js), once per running Worker and again every 10 minutes; a
// name Jira doesn't have files as "Submit a request or incident", so nothing is lost when a
// type is renamed or missing. Each request also gets its kind's label, best effort.
//
// The account is the one whose API token is in the Worker secrets JIRA_EMAIL and
// JIRA_API_TOKEN (set in Cloudflare from the key store, never in Git or the app).
//
// With an email, the person is made a customer of the service desk and the request is raised
// for them, so Kyle's replies reach their inbox. If any of that fails, the request is raised
// by Kyle's account instead, with the address in the details, so a message is never lost.

export const JIRA = {
  site: "https://kylepace.atlassian.net",
  projectKey: "SGD",
  general: "Submit a request or incident",
};

const TIMEOUT = 8000;
const LOOKUP_FOR = 10 * 60 * 1000;
let desk = { at: 0, id: "", types: new Map() };

/** For tests: forget the service desk and request types read so far. */
export function forgetDesk() {
  desk = { at: 0, id: "", types: new Map() };
}

const auth = (email, token) => `Basic ${btoa(`${email}:${token}`)}`;

async function call(fetcher, path, { email, token, body, method = "POST", experimental = false }) {
  const res = await fetcher(`${JIRA.site}${path}`, {
    method,
    headers: {
      authorization: auth(email, token),
      accept: "application/json",
      ...(body ? { "content-type": "application/json" } : {}),
      ...(experimental ? { "X-ExperimentalApi": "opt-in" } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(TIMEOUT),
  });
  let data = null;
  try { data = await res.json(); } catch {}
  return { ok: res.ok, status: res.status, data };
}

/** The service desk id for the SGD project and its request types by name. */
async function lookUp(creds, fetcher, now) {
  if (desk.id && now - desk.at < LOOKUP_FOR) return desk;
  const desks = await call(fetcher, "/rest/servicedeskapi/servicedesk?limit=100", { ...creds, method: "GET" }).catch(() => null);
  const id = desks?.ok ? String(desks.data?.values?.find((d) => d.projectKey === JIRA.projectKey)?.id ?? "") : "";
  if (!id) return desk.id ? desk : { at: 0, id: "", types: new Map() };
  const res = await call(fetcher, `/rest/servicedeskapi/servicedesk/${id}/requesttype?limit=100`, { ...creds, method: "GET" }).catch(() => null);
  const types = res?.ok && Array.isArray(res.data?.values)
    ? new Map(res.data.values.map((t) => [String(t.name).trim().toLowerCase(), String(t.id)]))
    : desk.types;
  desk = { at: now, id, types };
  return desk;
}

/** The reporter's Jira account id, making them a customer of the service desk if need be. */
async function customerFor(fetcher, deskId, address, creds) {
  const made = await call(fetcher, "/rest/servicedeskapi/customer", {
    ...creds, body: { email: address, displayName: address.split("@")[0] }, experimental: true,
  });
  let id = made.ok ? made.data?.accountId : "";
  if (!id) {
    const found = await call(fetcher, `/rest/servicedeskapi/servicedesk/${deskId}/customer?query=${encodeURIComponent(address)}`, {
      ...creds, method: "GET", experimental: true,
    });
    return found.data?.values?.find((c) => (c.emailAddress || "").toLowerCase() === address)?.accountId || "";
  }
  await call(fetcher, `/rest/servicedeskapi/servicedesk/${deskId}/customer`, { ...creds, body: { accountIds: [id] }, experimental: true }).catch(() => {});
  return id;
}

/**
 * File the request. Returns { ok: true, key } or { ok: false, reason } with a short reason
 * ("no_desk", "no_type", "http_401", "timeout", "network"), never the message's words.
 */
export async function fileRequest({ summary, description, email: replyTo, requestType = "", label = "" }, { email, token, fetcher = fetch, now = Date.now() }) {
  const creds = { email, token };
  try {
    const d = await lookUp(creds, fetcher, now);
    if (!d.id) return { ok: false, reason: "no_desk" };
    const typeId = d.types.get(requestType.trim().toLowerCase()) || d.types.get(JIRA.general.toLowerCase());
    if (!typeId) return { ok: false, reason: "no_type" };
    const body = { serviceDeskId: d.id, requestTypeId: typeId, requestFieldValues: { summary, description } };
    const onBehalf = replyTo ? await customerFor(fetcher, d.id, replyTo, creds).catch(() => "") : "";
    let res = await call(fetcher, "/rest/servicedeskapi/request", { ...creds, body: onBehalf ? { ...body, raiseOnBehalfOf: onBehalf } : body });
    if (!res.ok && onBehalf) res = await call(fetcher, "/rest/servicedeskapi/request", { ...creds, body });
    if (!res.ok) return { ok: false, reason: `http_${res.status}` };
    const key = res.data?.issueKey || "";
    if (key && label) {
      await call(fetcher, `/rest/api/3/issue/${encodeURIComponent(key)}`, { ...creds, method: "PUT", body: { update: { labels: [{ add: label }] } } }).catch(() => {});
    }
    return { ok: true, key };
  } catch (err) {
    return { ok: false, reason: err?.name === "TimeoutError" || err?.name === "AbortError" ? "timeout" : "network" };
  }
}
