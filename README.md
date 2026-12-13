# Seattle Grocery Deals

A static site that shows what's on sale in Seattle-area grocery flyers each week: every readable sale item for cooking (snacks and packaged convenience food are left out), the standouts, where to shop, and the same item compared across stores, plus links to every store's flyer. A new week is added every Friday.

Live site: https://seattlegrocery.deals/

## How it works

- `config/stores.json`: the stores, their flyer links and how to read them.
- `config/criteria.json`: how items are highlighted and ranked.
- `config/items.json`: normalized item keys, so prices can be compared across weeks and stores.
- `config/benchmarks.json`: US average prices from the Bureau of Labor Statistics.
- `config/site.json`: site title, paths, and the Amplitude API key (`amplitude_api_key`, public by design). `client/analytics.js` initializes Amplitude (analytics with autocapture, with privacy settings: Session Replay for 5% of visits with all text masked, no IP, no cookies, off for Global Privacy Control, Do Not Track or an opt-out on About). Automated browsers send nothing: headless Chrome, test runners, crawlers, agent browsers on desktop Linux, phone emulation on a desktop, and crawlers using years-old browser names (a copy of kp-design's `lib/automation.ts`; keep the two the same), and Kyle's own browsers are tagged with the user property `internal_user: true` after opening any page once with `?internal=on` (`?internal=off` clears it). In the app, the Simulator sets the same property (Deals Dev did too, until it was retired on 2026-12-13). `scripts/build.mjs` bundles `client/analytics.js` with esbuild into `dist/assets/analytics.js`. Remove the key to turn analytics off.
- `data/weeks/YYYY-MM-DD.json`: one file per week, named by that Friday's date.
- `schema/week.schema.json`: the JSON Schema for a week file.
- `scripts/validate.mjs`: schema plus cross checks (unit prices, percent off, printed prices only, no em dashes).
- `scripts/draft-week.mjs`: turns a weekly All Items note into a draft week file.
- `notes/all-items/`: the All Items note for each week written by the cloud routine.
- `scripts/build.mjs`: ranks items and renders the site into `dist/`.
- `site/assets/`: styles, the filter script, the list (`list.js`, kept in the browser), the logo, and the Atkinson Hyperlegible Next font (SIL Open Font License, see `fonts/OFL-atkinson-hyperlegible-next.txt`).
- `.github/workflows/pages.yml`: validates, builds and deploys to GitHub Pages on every push to `main`.
- `mcp/`: an MCP server so AI assistants can look up the week's deals. A separate Cloudflare Worker that reads the site's `/api/week.json`; see [mcp/README.md](mcp/README.md). The page about it is `/mcp/` (`mcpPage` in `scripts/build.mjs`, address in `config/site.json` as `mcp_url`, share image from `node scripts/mcp-og.mjs`).
- `/how-it-works/` on the site explains the whole flow in plain words (`howPage` in `scripts/build.mjs`, share image from `node scripts/how-og.mjs`).

## Commands

```
npm install
npm run validate     # check all week files and config
npm run build        # build dist/
npm run check        # both
npm run serve        # build for / and preview at http://localhost:8080
npm run draft -- "path/to/All Items YYYY-MM-DD.md"
```

Requires Node 20 or newer. The only dependencies are Ajv and ajv-formats, used for schema validation.

## Docs

- [ROUTINE.md](ROUTINE.md): the Friday cloud routine that reads the flyers and opens a pull request.
- [UPDATING.md](UPDATING.md): how to make a week's file.
- [ADDING-A-STORE.md](ADDING-A-STORE.md): how to add a store.

Prices come from store flyers and can change. Not affiliated with any store.
