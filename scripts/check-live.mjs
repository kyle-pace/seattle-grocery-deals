// Checks that what GitHub Pages serves is what the build made.
//
// Why: on 2026-12-13 a deploy went through green, but Pages served the homepage as an empty
// file for about 90 minutes while every other page was fine. Nothing in the build was wrong,
// so no test could catch it; only looking at the live site could.
//
// Two modes:
//   node scripts/check-live.mjs --manifest dist
//     Prints a fingerprint (size and SHA-256) of the key pages in dist/, as one line of JSON.
//     The build job saves it as a job output.
//   node scripts/check-live.mjs --check '<that JSON>'
//     Loads each page from the live site and compares. A page that hasn't updated yet is
//     retried (Pages can take a minute to serve a new deploy) for up to --wait seconds. Exits 1
//     if any page still doesn't match, and posts to Discord (#sgd) either way it ends badly.
//     --healed: this run is the automatic redeploy, so say "fixed" in Discord when it passes.
//     --deploy-failed: Pages turned this run's deploy down, so the live site is still the last
//     one. Checks only that each page loads and isn't empty, posts that the deploy failed and
//     whether the site is still up, and exits 1.

import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { postToDiscord } from "./discord.mjs";

export const SITE = "https://seattlegrocery.deals";

// The pages that matter most: the homepage, a few top-level pages, the script and styles every
// page loads, and the week file the app reads. Each one is a file in dist/.
export const PAGES = [
  { path: "/", file: "index.html" },
  { path: "/about/", file: "about/index.html" },
  { path: "/stores/", file: "stores/index.html" },
  { path: "/weeks/", file: "weeks/index.html" },
  { path: "/assets/app.js", file: "assets/app.js" },
  { path: "/assets/style.css", file: "assets/style.css" },
  { path: "/api/week.json", file: "api/week.json" },
];

export const fingerprint = (buf) => ({
  bytes: buf.byteLength,
  sha256: createHash("sha256").update(buf).digest("hex"),
});

export async function makeManifest(distDir, pages = PAGES) {
  const out = {};
  for (const p of pages) out[p.path] = fingerprint(await readFile(join(distDir, p.file)));
  return out;
}

// What's wrong with one live page, in words, or null when it matches.
export function problemWith(path, expected, live) {
  if (live.error) return `${path}: couldn't load it (${live.error})`;
  if (live.status !== 200) return `${path}: HTTP ${live.status}`;
  if (live.bytes === 0) return `${path}: served as an empty file (expected ${expected.bytes.toLocaleString("en-US")} bytes)`;
  if (live.bytes !== expected.bytes || live.sha256 !== expected.sha256) {
    return `${path}: doesn't match this deploy (${live.bytes.toLocaleString("en-US")} bytes live, ${expected.bytes.toLocaleString("en-US")} built)`;
  }
  return null;
}

async function loadLive(path, stamp) {
  // A query string the CDN hasn't seen, so we get what Pages serves now, not a cached copy.
  const url = `${SITE}${path}${path.includes("?") ? "&" : "?"}live-check=${stamp}`;
  try {
    const res = await fetch(url, { headers: { "cache-control": "no-cache" }, signal: AbortSignal.timeout(30_000) });
    const buf = Buffer.from(await res.arrayBuffer());
    return { status: res.status, ...fingerprint(buf) };
  } catch (e) {
    return { error: e.message ?? String(e) };
  }
}

// For when the deploy didn't happen: the live pages are an older build, so only check that
// each one loads and isn't empty.
export function stillUp(path, live) {
  if (live.error) return `${path}: couldn't load it (${live.error})`;
  if (live.status !== 200) return `${path}: HTTP ${live.status}`;
  if (live.bytes === 0) return `${path}: served as an empty file`;
  return null;
}

// Checks every page, retrying the ones that don't match until they do or time runs out.
// Returns the list of problems still left (empty when everything matches).
export async function checkLive(manifest, { waitSeconds = 300, everySeconds = 20, load = loadLive, sleep } = {}) {
  sleep ??= (ms) => new Promise((r) => setTimeout(r, ms));
  const deadline = Date.now() + waitSeconds * 1000;
  let left = Object.keys(manifest);
  let problems = [];
  for (let attempt = 1; ; attempt++) {
    const stamp = `${Date.now()}-${attempt}`;
    problems = [];
    const still = [];
    for (const path of left) {
      const p = problemWith(path, manifest[path], await load(path, stamp));
      if (p) { problems.push(p); still.push(path); }
    }
    left = still;
    if (!left.length) return [];
    console.log(`Attempt ${attempt}: ${left.length} page(s) not right yet:\n  ${problems.join("\n  ")}`);
    if (Date.now() + everySeconds * 1000 > deadline) return problems;
    await sleep(everySeconds * 1000);
  }
}

const args = process.argv.slice(2);
const flag = (name) => { const i = args.indexOf(name); return i === -1 ? undefined : args[i + 1] ?? ""; };

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  if (flag("--manifest") !== undefined) {
    process.stdout.write(JSON.stringify(await makeManifest(flag("--manifest") || "dist")) + "\n");
  } else if (flag("--check") !== undefined) {
    const manifest = JSON.parse(flag("--check"));
    const post = (content) => postToDiscord(content, { username: "Site monitor" });
    const runUrlEarly = process.env.GITHUB_RUN_URL ?? "";
    if (args.includes("--deploy-failed")) {
      const stamp = `${Date.now()}-df`;
      const down = [];
      for (const path of Object.keys(manifest)) {
        const p = stillUp(path, await loadLive(path, stamp));
        if (p) down.push(p);
      }
      await post([
        "**Deploy failed: GitHub Pages didn't take this run's deploy**",
        down.length ? "The live site has problems too:" : "The live site is still up, showing the last good deploy. The next push or the hourly rebuild tries again.",
        ...down.map((p) => `- ${p}`),
        runUrlEarly ? `Run: <${runUrlEarly}>` : "",
      ].filter(Boolean).join("\n"));
      console.error(`::error::The deploy failed. ${down.length ? down.join("; ") : "Live site still up."}`);
      process.exit(1);
    }
    const healed = args.includes("--healed");
    const willHeal = args.includes("--will-redeploy");
    const runUrl = process.env.GITHUB_RUN_URL ?? "";
    const problems = await checkLive(manifest, { waitSeconds: Number(flag("--wait") ?? 300) });
    if (!problems.length) {
      console.log(`Live site matches this deploy (${Object.keys(manifest).length} pages checked).`);
      if (healed) await post(`**Fixed: seattlegrocery.deals is serving the right pages again** after an automatic redeploy.${runUrl ? `\nRun: <${runUrl}>` : ""}`);
    } else {
      const next = healed
        ? "The automatic redeploy didn't fix it. It needs a look."
        : willHeal ? "Redeploying automatically; I'll post again when it's checked." : "";
      await post([
        `**Site problem: seattlegrocery.deals isn't serving what was deployed**`,
        ...problems.map((p) => `- ${p}`),
        next,
        runUrl ? `Run: <${runUrl}>` : "",
      ].filter(Boolean).join("\n"));
      console.error(`::error::Live site doesn't match this deploy:\n${problems.join("\n")}`);
      process.exit(1);
    }
  } else {
    console.error("Usage: check-live.mjs --manifest <dist> | --check '<manifest json>' [--wait seconds] [--healed] [--will-redeploy]");
    process.exit(2);
  }
}
