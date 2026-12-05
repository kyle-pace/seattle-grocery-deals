// Step 0 of the desktop flyer routine (MODE: desktop in ROUTINE.md).
//
//   node scripts/desktop-due.mjs                 which desktop-only stores are due or late
//   node scripts/desktop-due.mjs --mark a,b      record that a late notice went out today for stores a and b
//
// A store is DUE when its live flyer's valid_through is today or earlier (Pacific),
// or its status is not "full"/"partial". It is LATE (pending a look at its page)
// when valid_through is before today. Late notices already sent today are listed
// from work/late-notified-<date>.txt so the routine notifies at most once per store per day.
// One plain command so the scheduled task can run it without a permission prompt.

import { readFileSync, readdirSync, writeFileSync, existsSync, mkdirSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const STORES = ['red-apple', 'pcc', 'seafood-city', 'tnt'];
const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Los_Angeles' }).format(new Date());
const markerPath = join(ROOT, 'work', `late-notified-${today}.txt`);

const readMarker = () =>
  existsSync(markerPath)
    ? readFileSync(markerPath, 'utf8').split(/\s+/).filter(Boolean)
    : [];

const markIdx = process.argv.indexOf('--mark');
if (markIdx !== -1) {
  const add = (process.argv[markIdx + 1] || '').split(',').map((s) => s.trim()).filter(Boolean);
  const bad = add.filter((s) => !STORES.includes(s));
  if (!add.length || bad.length) {
    console.error(`--mark needs a comma list of: ${STORES.join(', ')}${bad.length ? ` (unknown: ${bad.join(', ')})` : ''}`);
    process.exit(2);
  }
  const all = [...new Set([...readMarker(), ...add])];
  mkdirSync(dirname(markerPath), { recursive: true });
  writeFileSync(markerPath, all.join('\n') + '\n');
  console.log(`Marked late-notified for ${today}: ${all.join(', ')}`);
  process.exit(0);
}

const weeksDir = join(ROOT, 'data', 'weeks');
const newest = readdirSync(weeksDir).filter((f) => /^\d{4}-\d{2}-\d{2}\.json$/.test(f)).sort().pop();
const week = JSON.parse(readFileSync(join(weeksDir, newest), 'utf8'));
const notified = readMarker();

const rows = STORES.map((store) => {
  const f = (week.flyers || []).find((x) => x.store === store);
  const status = f?.status ?? 'missing';
  const through = f?.valid_through ?? null;
  const due = !f || !['full', 'partial'].includes(status) || !through || through <= today;
  const ended = !through || through < today;
  return { store, status, valid_from: f?.valid_from ?? null, valid_through: through, due, ended, notified_today: notified.includes(store) };
});

const due = rows.filter((r) => r.due);
console.log(`Today (Pacific): ${today}   Newest week file: data/weeks/${newest}`);
for (const r of rows) {
  const tags = [r.due ? 'DUE' : 'current', r.due && r.ended ? 'ended (late if page shows nothing newer)' : null, r.notified_today ? 'late notice already sent today' : null].filter(Boolean);
  console.log(`${r.store.padEnd(13)} ${r.status.padEnd(8)} ${r.valid_from ?? '?'} to ${r.valid_through ?? '?'}   ${tags.join('; ')}`);
}
console.log(
  due.length
    ? `DUE: ${due.map((r) => r.store).join(', ')}`
    : `All four desktop flyers are current through ${rows.map((r) => `${r.store} ${r.valid_through}`).join(', ')}`
);
