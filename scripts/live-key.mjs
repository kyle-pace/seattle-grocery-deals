// What a store has live in a week file, as one string: the flyer watcher (watch-flyers.mjs)
// saves it when it spots a new flyer and says the update landed once it changes.
//
// It covers the flyer's start date and links and a hash of the store's items, because some
// updates change only the items: Central Co-op's weekly produce sale turns over inside a
// Co+op Deals flyer whose dates and PDF stay the same. On 2026-12-10 that update landed but
// the watcher, which only looked at the dates and links, kept restarting the routine and then
// reported it as stuck (issue #82).
import { createHash } from "node:crypto";

export function liveKey(week, store) {
  const f = (week.flyers ?? []).find((x) => x.store === store);
  if (!f) return "";
  const items = (week.items ?? []).filter((i) => i.store === store);
  const hash = createHash("sha256").update(JSON.stringify(items)).digest("hex").slice(0, 12);
  return `${f.valid_from ?? ""}|${(f.links ?? []).map((l) => l.url).join(" ")}|${hash}`;
}
