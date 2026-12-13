// Posts the owner's flyer alerts to the #sgd channel in Kyle's Discord server, through a
// channel webhook. Used by scripts/flyer-alerts.mjs alongside the Deals Dev push and the
// GitHub issue, so a missed flyer or a "Think this is wrong?" report shows up where Kyle
// already tracks the project. scripts/check-live.mjs posts there too, as "Site monitor".
//
// Needs DISCORD_WEBHOOK_URL (a GitHub Actions secret). Without it, posting is skipped with a
// note and the other channels still run.

const SITE = "https://seattlegrocery.deals";

// What each kind of alert is called in the channel.
const LABEL = {
  overdue: "Flyer overdue",
  watch: "Flyer watcher can't read a page",
  stuck: "Flyer update never landed",
  reported: "Someone says a flyer status is wrong",
};

// Discord caps a message at 2000 characters.
const clip = (s, n = 1900) => (s.length > n ? `${s.slice(0, n - 1)}…` : s);

// The text for one alert. `issueUrl` and `runUrl` are optional.
export function alertMessage(alert, { issueUrl = "", runUrl = "", again = false } = {}) {
  const head = again ? `**Another report: ${alert.title}**` : `**${LABEL[alert.kind] ?? "Flyer alert"}: ${alert.title}**`;
  const links = [
    `Store page: <${SITE}/stores/${alert.store}/>`,
    issueUrl ? `Issue: <${issueUrl}>` : "",
    runUrl ? `Run: <${runUrl}>` : "",
  ].filter(Boolean).join("\n");
  return clip([head, alert.body, links].filter(Boolean).join("\n"));
}

// The text when an alert's problem has gone away.
export function resolvedMessage(alert, { issueUrl = "" } = {}) {
  return clip(`Fixed: ${alert.title}${issueUrl ? `\n<${issueUrl}>` : ""}`);
}

// Posts one message. Returns true when Discord took it (or in a dry run), false otherwise.
// Never throws, so a Discord outage can't stop the push or the issues.
export async function postToDiscord(content, { url = process.env.DISCORD_WEBHOOK_URL, dryRun = false, username = "Flyer alerts" } = {}) {
  if (dryRun || !url) {
    console.log(`Discord${dryRun ? " (dry run)" : " skipped (no DISCORD_WEBHOOK_URL)"}: ${content.split("\n")[0]}`);
    return dryRun;
  }
  try {
    const res = await fetch(url, {
      method: "POST",
      headers: { "content-type": "application/json" },
      // No pings: an alert never @mentions anyone, whatever a store page or report says.
      body: JSON.stringify({ username, content, allowed_mentions: { parse: [] } }),
      signal: AbortSignal.timeout(15_000),
    });
    if (!res.ok) { console.error(`Discord post failed (${res.status}): ${(await res.text()).slice(0, 300)}`); return false; }
    console.log(`Posted to Discord: ${content.split("\n")[0]}`);
    return true;
  } catch (e) {
    console.error(`Discord post failed: ${e.message ?? e}`);
    return false;
  }
}
