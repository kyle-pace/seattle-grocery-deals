# Seattle Grocery Deals MCP server

Lets an AI assistant (Claude, ChatGPT, or anything else that speaks MCP) look up this week's deals: "what's on sale at Uwajimaya?", "who has chicken thighs this week?", "where should I shop if I'm cooking vegetarian?".

Live at `https://mcp.seattlegrocery.deals` (since November 11, 2026).

It is a small Cloudflare Worker with no data of its own. Every answer comes from the same public feed the iPhone app reads, `https://seattlegrocery.deals/api/week.json`, so the site stays the one source of truth and a new flyer shows up here within about five minutes of going live. Read-only, no sign-in, and nothing about the person asking is stored.

It also takes "Think this is wrong?" reports from the site and the app (`src/reports.js`): `POST /report` with `{"store": "<id>", "about": "flyer"}`, and `GET /reports` for the flyer watcher, which checks each reported store and alerts the owner. Per store it keeps a count and the first and latest times, for a week, in the `REPORTS` KV namespace; nothing about who reported.

It also carries the site's "Get in touch" form (`src/contact.js`, since 2026-12-13): `POST /contact` with `{"kind": "feedback", "note": "...", "email"?, "store"?, "deal"?, "page"?, "app"?}` files a request in Kyle's Jira Service Management, in the Seattle Grocery Deals space (project key `SGD`), as the request type named for its kind, with a label (`src/jira.js`, the one file that talks to Jira; ported from Recipe Aha's). It needs the Worker secrets `JIRA_EMAIL` and `JIRA_API_TOKEN` (from the key store, set with `npx wrangler secret put` in `mcp/`, never in Git) and the two rate limits in `wrangler.jsonc` (3 a minute per visitor, 20 a minute for everyone). Without them, or before the SGD space exists, it answers 503 or 502 and the form says to email hello@seattlegrocery.deals. Nothing about a message is logged but a status and a short reason.

## Tools

| Tool | What it answers |
| --- | --- |
| `this_week` | The front page in one answer: stores ranked by how good their week is, the 10 best single deals, what's in season. |
| `plan_trip` | One store for a shopping list: which single store has the most of the items on sale, with its best deal for each and what it's missing. |
| `search_deals` | Ingredients (several at once, separated by commas), or browse by store, aisle, rating or vegetarian. Ended deals are left out. |
| `list_stores` | Every store covered: what it is, addresses, flyer dates, weekly ad link, delivery. |
| `find_places` | Farmers markets and independent shops with no flyer: what each is known for, hours, markets open in the next 7 days, EBT matching, Fresh Bucks, ordering and delivery. Reads `/api/places.json`. |

Prices are passed through exactly as the site shows them ("$2.99/lb", "2 for $6.00"); nothing is recomputed here.

## Your stores

People shop one store per trip, at stores they like. Every tool takes `stores` (where the person shops) and `skip_stores` (where they don't), as ids or names. The server still keeps nothing: the stores arrive one of two ways.

- **On the call.** The server's instructions tell the assistant to pass the person's stores every time, and to ask which stores they use before recommending if it doesn't know. An assistant with memory carries them between chats.
- **In the address.** `https://mcp.seattlegrocery.deals/?stores=uwajimaya,pcc&skip=99-ranch` sets them as the default for that connection (`defaultsFrom` in `src/index.js`); stores on a call win. The page at https://seattlegrocery.deals/mcp/ has a picker that builds this address, starting from the site's own Your stores.

What changes with `stores`, following the app's "Best of your stores" rules (HANDOFF.md, 2026-11-07):

- `this_week` ranks only those stores and takes the best single deals from them. One other store shows under `elsewhere` only when it has 5+ standouts and beats the person's best by 1.5x, or theirs is having a quiet week. A picked store with nothing listed stays, with its weekly ad link.
- `search_deals` searches only those stores and counts matches at the others under `elsewhere`. `everywhere: true` searches them all; `store` (one store) wins over both.
- `plan_trip` compares only those stores, and names another under `elsewhere` only if it covers more of the list.
- `list_stores` still lists every store, the person's first and marked `yours`.
- `skip_stores` are left out of everything except `list_stores`, where they are marked `skipped`.

## How it fits together

- `src/deals.js`: the answers, as plain functions over the feed. No network, no MCP.
- `src/index.js`: the Worker. Fetches the feed (kept in memory for five minutes), describes the four tools, and hands requests to `createMcpHandler` from Cloudflare's Agents SDK, which speaks MCP over Streamable HTTP at the bare address (and at `/mcp`, where it started). Opening the address in a browser goes to the page about it, `https://seattlegrocery.deals/mcp/` (`mcpPage` in `scripts/build.mjs`), which has the Add to Claude button. Stateless: a fresh server per request, no sessions, no storage.
- `wrangler.jsonc`: the Worker's settings. `FEED_URL` is where the feed lives.
- `test/deals.test.mjs`: checks for the answers, on a small made-up feed (`npm test`, no install needed; also runs in the site's build).
- `test/try.mjs`: connects with the official MCP client and calls every tool (`npm run try`).

## Run it

```sh
cd mcp
npm install
npm test             # the logic
npm run dev          # the Worker at http://localhost:8787
npm run try          # in another terminal: call every tool
```

To try it against a local build of the site instead of the live feed: `npm run serve` in the repo root, then `npx wrangler dev --var FEED_URL:http://localhost:8080/api/week.json`.

## Deploy

Cloudflare Workers Builds deploys it from `main`, like the labs on kylepace.dev. The Worker is `seattle-grocery-deals-mcp`, set up in the Cloudflare dashboard like this:

- Repository: `kyle-pace/seattle-grocery-deals`, branch `main`
- Root directory: `mcp`
- Build command: none. Deploy command: `npx wrangler deploy`
- Build watch paths: include `mcp/*`, so flyer updates don't redeploy it
- Build token: its own, "seattle-grocery-deals-mcp build token", like the other Workers
- Preview builds off (the `flyer-watch` branch changes every 30 minutes), Cloudflare Access off (assistants need to reach it without a login)

After a deploy, check it: `npm run try -- https://mcp.seattlegrocery.deals`.

### The address

`mcp.seattlegrocery.deals` is served by Cloudflare even though this domain's DNS stays at Porkbun. Three pieces make that work:

- On the kylepace.dev zone in Cloudflare: a placeholder record `fallback.kylepace.dev` (A `192.0.2.1`, proxied) set as the fallback origin, and `mcp.seattlegrocery.deals` added under SSL/TLS > Custom Hostnames.
- At Porkbun: `mcp` CNAME `fallback.kylepace.dev`, and `_acme-challenge.mcp` CNAME `mcp.seattlegrocery.deals.4608829d295ffc26.dcv.cloudflare.com`, which lets Cloudflare issue and renew the certificate on its own.
- In `wrangler.jsonc`: the route `mcp.seattlegrocery.deals/*` on the kylepace.dev zone, and `ALLOWED_HOSTNAMES`, the hosts the handler answers on.

The first address, `https://seattle-grocery-deals-mcp.mail-4dd.workers.dev/mcp`, still works.

## Connect an assistant

The easy way is the page: https://seattlegrocery.deals/mcp/. Its button opens Claude's add-connector dialog with the name and address filled in (a link format Claude doesn't document, so the written steps stay on the page too).

The address is `https://mcp.seattlegrocery.deals`.

- Claude: Settings > Connectors > Add custom connector, paste the address.
- Claude Code: `claude mcp add --transport http seattle-grocery-deals https://mcp.seattlegrocery.deals`
- Others: anywhere that takes a "remote MCP server" or "Streamable HTTP" address.
