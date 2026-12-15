// Filters, search and sorting for deal lists, the "Vegetarian" chip kept in localStorage,
// the delivery chip on the Stores page, the edition notes, and date-based notices.
(function () {
  var KEY_VEG = "sgd.vegOnly";
  var root = document.documentElement;

  function load(key, fallback) {
    try {
      var v = localStorage.getItem(key);
      return v == null ? fallback : JSON.parse(v);
    } catch (e) {
      return fallback;
    }
  }
  function save(key, value) {
    try { localStorage.setItem(key, JSON.stringify(value)); } catch (e) {}
  }
  function all(sel, el) { return Array.prototype.slice.call((el || document).querySelectorAll(sel)); }

  var vegOnly = load(KEY_VEG, false);
  var area = document.querySelector("[data-filterable]");
  var search = document.querySelector("[data-search]");
  var storeSel = document.querySelector('[data-filter="store"]');
  var sortSel = document.querySelector("[data-sort]");
  // "Not ending today" or "3+ days left": the fewest days a deal must have left, counting today.
  // Kept in localStorage like Vegetarian, so it follows you from page to page.
  var KEY_ENDS = "sgd.endsMin";
  var endsSel = document.querySelector('[data-filter="ends"]');
  var endsMin = +load(KEY_ENDS, 0) || 0;
  if (endsSel) endsSel.value = String(endsMin);
  function enoughLeft(iso) { return !endsMin || !iso || daysUntil(iso) + 1 >= endsMin; }
  var home = document.querySelector("[data-home]");
  var results = document.querySelector("[data-results]");

  function query() { return search ? search.value.trim().toLowerCase() : ""; }

  function rowOk(el, q) {
    if (vegOnly && el.dataset.veg === "0") return false;
    if (el.dataset.hl && el.dataset.hl.indexOf(vegOnly ? "v" : "a") === -1) return false;
    if (storeSel && storeSel.value && el.dataset.store !== storeSel.value) return false;
    if (!enoughLeft(el.dataset.ends)) return false;
    if (q && el.dataset.text && el.dataset.text.indexOf(q) === -1) return false;
    return true;
  }

  function apply() {
    root.classList.toggle("veg-on", vegOnly);
    all("[data-veg-toggle]").forEach(function (b) { b.setAttribute("aria-pressed", vegOnly ? "true" : "false"); });
    if (!area) { showEnding(); return; }
    var q = query();
    // On the home page, a search swaps the summary sections for the full list.
    if (home && results) {
      home.hidden = Boolean(q);
      results.hidden = !q;
    }
    var scope = results && !results.hidden ? results : home && results ? home : area;
    var shown = 0;
    all(".deal", area).forEach(function (el) {
      var ok = rowOk(el, scope === home ? "" : q);
      el.hidden = !ok;
      if (ok && scope.contains(el)) shown++;
    });
    all("[data-group]", scope).forEach(function (g) {
      var n = all(".deal", g).filter(function (r) { return !r.hidden; }).length;
      g.hidden = n === 0;
      var c = g.querySelector("[data-group-count]");
      if (c) c.textContent = n;
    });
    // Store cards on This week: the first three deals that pass the filters, are still on today
    // (the page can be built before midnight and read after) and aren't already in Best single
    // deals. The build sends enough for every filter mix. A card left with none steps out of
    // the ranking (rankStores) rather than sit empty beside a full one.
    var mode = vegOnly ? "v" : "a";
    all("[data-store-card]").forEach(function (card) {
      var n = 0;
      all("[data-card-row]", card).forEach(function (el) {
        var ok = !el.hidden && (el.dataset.pick || "").indexOf(mode) < 0 && !(el.dataset.ends && el.dataset.ends < today) && n < 3;
        el.hidden = !ok;
        if (ok) n++;
      });
      card.toggleAttribute("data-none", n === 0);
    });
    // Then Best of your stores, then the store picker on top.
    rankStores();
    if (home && storeSel && storeSel.value) all("[data-store-card]", home).forEach(function (li) {
      if (li.dataset.storeCard !== storeSel.value) li.hidden = true;
    });
    var count = scope.querySelector("[data-count]");
    if (count) {
      count.textContent = (q ? shown + (shown === 1 ? " deal matches “" : " deals match “") + search.value.trim() + "”" : "Showing " + shown + (shown === 1 ? " deal" : " deals")) +
        (vegOnly ? ", vegetarian only" : "") + (endsMin === 2 ? ", not ending today" : endsMin ? ", with " + endsMin + "+ days left" : "") + (storeSel && storeSel.value ? ", at " + storeSel.options[storeSel.selectedIndex].text : "") + ".";
    }
    // With nothing to show, the empty state says it; the count stays for screen readers.
    if (count) count.classList.toggle("sr-only", shown === 0);
    var empty = scope.querySelector("[data-empty]");
    if (empty) {
      empty.hidden = shown !== 0;
      var msg = empty.querySelector("[data-empty-msg]");
      if (msg) msg.textContent = q ? "Nothing matches “" + search.value.trim() + "”. New flyers come in all week, so check back soon." : empty.dataset.fallback;
    }
    showEnding();
  }

  // Best of your stores (This week). Your stores live in localStorage (sgd.stores), apart from
  // the app's. The build gives each store card its rank score and whether it's a quiet week
  // there (scripts/lib.mjs storeRanks), plain and vegetarian. With no stores picked, every
  // store is ranked; with one, that store's week; with more, the picked ones best first. One
  // store you didn't pick can show under Elsewhere when it's clearly ahead, and picked stores
  // with no deals listed (flyer not read) stay at the bottom with a link to their ad.
  var KEY_STORES = "sgd.stores";
  var yours = document.querySelector("[data-yours]");
  var picked = load(KEY_STORES, []);
  if (!Array.isArray(picked)) picked = [];
  function track(name, props) {
    document.dispatchEvent(new CustomEvent("sgd:track", { detail: { name: name, props: props || {} } }));
  }
  // The header heart (Buy Me a Coffee).
  var heart = document.querySelector("[data-support]");
  if (heart) heart.addEventListener("click", function () { track("Tapped Support", { path: location.pathname }); });
  // The app (2026-12-14, on the App Store): Apple's badge on /app/ (data-app-store, to the
  // store). Taps on Safari's own banner can't be counted.
  document.addEventListener("click", function (e) {
    var a = e.target.closest && e.target.closest("[data-app-store]");
    if (a) track("Opened App Store Link", { opened_from: a.dataset.appStore });
  });
  function num(li, key) { return +(vegOnly && li.dataset[key + "V"] != null ? li.dataset[key + "V"] : li.dataset[key]) || 0; }
  function quietAt(li) { return vegOnly ? li.hasAttribute("data-quiet-v") : li.hasAttribute("data-quiet"); }
  function rankStores() {
    if (!yours) return;
    var list = yours.querySelector("[data-rank-list]");
    var elseList = yours.querySelector("[data-elsewhere-list]");
    var cards = all("[data-store-card]", yours);
    cards.forEach(function (li) { list.appendChild(li); li.classList.remove("store-card-best"); });
    // A store with no vegetarian deals can't be best when Vegetarian is on.
    // A store with nothing left under the filters (Vegetarian, When it ends) or still on today
    // can't be ranked: it has no card, and a picked one is named in a note instead.
    var usable = cards.filter(function (li) { return !li.hasAttribute("data-none"); });
    usable.sort(function (a, b) { return num(b, "score") - num(a, "score"); });
    var mine = picked.length ? usable.filter(function (li) { return picked.indexOf(li.dataset.storeCard) >= 0; }) : usable;
    cards.forEach(function (li) { li.hidden = mine.indexOf(li) < 0; });
    mine.forEach(function (li) { list.appendChild(li); });
    cards.forEach(function (li) {
      var badge = li.querySelector("[data-best-badge]");
      if (badge) badge.hidden = true;
      var nf = li.querySelector("[data-new-flyer]");
      if (nf) nf.hidden = li.dataset.from !== today;
    });
    var best = mine[0];
    var quiet = best ? quietAt(best) : false;
    if (best && mine.length > 1 && !quiet) {
      best.classList.add("store-card-best");
      best.querySelector("[data-best-badge]").hidden = false;
    }
    // Elsewhere: the best store you didn't pick, when it's clearly ahead of all of yours.
    var other = picked.length ? usable.filter(function (li) { return mine.indexOf(li) < 0; })[0] : null;
    var ahead = other && num(other, "standouts") >= 5 && !quietAt(other) &&
      (!best || num(other, "score") >= 1.5 * num(best, "score") || quiet);
    var elsewhere = yours.querySelector("[data-elsewhere]");
    elsewhere.hidden = !ahead;
    if (ahead) { other.hidden = false; elseList.appendChild(other); }
    var note = yours.querySelector("[data-quiet-note]");
    var none = cards.filter(function (li) { return li.hasAttribute("data-none") && picked.indexOf(li.dataset.storeCard) >= 0; })
      .map(function (li) { return li.dataset.name; });
    // "No deals listed at your stores yet" isn't true when the filters are what emptied them.
    note.hidden = !(picked.length && (quiet || (!best && !none.length)));
    if (!note.hidden) {
      var names = mine.map(function (li) { return li.dataset.name; });
      note.innerHTML = "";
      var b = document.createElement("b");
      b.textContent = best ? "A quiet week at " + (names.length > 2 ? "your stores" : names.join(" and ")) : "No deals listed at your stores yet";
      note.appendChild(b);
      note.appendChild(document.createTextNode(" " + (ahead ? other.dataset.name + " has " + num(other, "standouts") + " standouts, if you can get there." : "New flyers come in through the week, so check back soon.")));
    }
    var fnote = yours.querySelector("[data-filtered-note]");
    if (fnote) {
      var what = (vegOnly ? " vegetarian" : "") + (endsMin === 2 ? " that isn't ending today" : endsMin ? " with " + endsMin + "+ days left" : vegOnly ? "" : " on sale today");
      var who = none.length > 2 ? none.slice(0, -1).join(", ") + " and " + none[none.length - 1] : none.join(" and ");
      fnote.textContent = none.length ? who + (none.length === 1 ? " has" : " have") + " nothing" + what + "." : "";
      fnote.hidden = !none.length;
    }
    // Picked stores with no deals listed this week.
    all("[data-unread-card]", yours).forEach(function (li) { li.hidden = picked.indexOf(li.dataset.unreadCard) < 0; });
    var title = yours.querySelector("[data-yours-title]"), sub = yours.querySelector("[data-yours-sub]");
    var pickedNames = all("[data-pick-store]", yours).filter(function (c) { return picked.indexOf(c.value) >= 0; })
      .map(function (c) { return c.parentNode.querySelector(".pick-name").textContent; });
    title.textContent = !picked.length ? "Best stores this week" : picked.length === 1 ? "This week at " + pickedNames[0] : "Best of your stores";
    sub.textContent = !picked.length ? "Pick your stores to rank just those" : vegOnly ? "Ranked by vegetarian deals" : "Ranked by this week's deals";
    yours.querySelector("[data-yours-names]").textContent = pickedNames.length ? pickedNames.join(", ") : "None picked yet";
  }
  if (yours) {
    all("[data-pick-store]", yours).forEach(function (c) {
      c.checked = picked.indexOf(c.value) >= 0;
      c.addEventListener("change", function () {
        picked = all("[data-pick-store]", yours).filter(function (x) { return x.checked; }).map(function (x) { return x.value; });
        save(KEY_STORES, picked);
        track("Changed Your Stores", { count: picked.length, store: c.value, added: c.checked, source: "web" });
        apply();
      });
    });
    // Done under the store picker closes it and puts focus back on its summary.
    var pickDone = yours.querySelector("[data-pick-done]");
    if (pickDone) pickDone.addEventListener("click", function () {
      var d = pickDone.closest("details");
      d.open = false;
      d.querySelector("summary").focus();
    });
    yours.addEventListener("click", function (e) {
      var a = e.target.closest("[data-open-store]");
      if (!a) return;
      var li = a.closest("[data-store-card]");
      var inElse = !!li.closest("[data-elsewhere]");
      var shown = all("[data-rank-list] > [data-store-card]", yours).filter(function (x) { return !x.hidden; });
      track("Opened Store Card", { store: li.dataset.storeCard, position: inElse ? 0 : shown.indexOf(li) + 1,
        section: inElse ? "elsewhere" : picked.length ? "yours" : "all", stores_picked: picked.length, veg_only: vegOnly });
    });
  }

  function sortRows() {
    var by = sortSel ? sortSel.value : "rank";
    var key = {
      rank: function (el) { return +el.dataset.rank; },
      off: function (el) { return -(+el.dataset.off) * 1000 + +el.dataset.rank / 1000; },
      // Unit price when there is one, as the app sorts ("99¢ ea" no longer beats "89¢/lb").
      price: function (el) { return +(el.dataset.unit || el.dataset.price); },
      name: null,
    }[by];
    all("[data-sortable]").forEach(function (ul) {
      var rows = all(":scope > .deal", ul);
      // Ended deals stay at the bottom whatever the sort.
      var end = function (el) { return el.classList.contains("deal-ended") ? 1 : 0; };
      rows.sort(function (a, b) { return end(a) - end(b) || (key ? key(a) - key(b) : a.dataset.name.localeCompare(b.dataset.name)); });
      rows.forEach(function (r) { ul.appendChild(r); });
    });
  }

  all("[data-veg-toggle]").forEach(function (b) {
    b.addEventListener("click", function () {
      vegOnly = !vegOnly;
      save(KEY_VEG, vegOnly);
      apply();
    });
  });
  if (search) search.addEventListener("input", apply);
  if (storeSel) storeSel.addEventListener("change", apply);
  if (endsSel) endsSel.addEventListener("change", function () {
    endsMin = +endsSel.value || 0;
    save(KEY_ENDS, endsMin);
    apply();
  });
  if (sortSel) sortSel.addEventListener("change", function () { sortRows(); apply(); });

  // Stores page: only stores that deliver.
  var deliv = document.querySelector("[data-deliv-toggle]");
  if (deliv) deliv.addEventListener("click", function () {
    var on = deliv.getAttribute("aria-pressed") !== "true";
    deliv.setAttribute("aria-pressed", on ? "true" : "false");
    var tiles = all("[data-store-tiles] > li");
    tiles.forEach(function (li) { li.hidden = on && !li.hasAttribute("data-delivers"); });
    var none = document.querySelector("[data-deliv-empty]");
    if (none) none.hidden = tiles.some(function (li) { return !li.hidden; });
  });

  // "Think this is wrong?" on a picked store with no deals: sends just the store's id to the
  // server (mcp/src/reports.js), and the flyer watcher checks it and tells the owner. Sent as
  // text/plain so the browser doesn't need a preflight. Remembered per store for the edition,
  // so a reload doesn't offer it again.
  var reportList = document.querySelector("[data-report-url]");
  if (reportList) {
    var REPORTED = "sgd.reported";
    var weekEl = document.querySelector("[data-edition]");
    var reportWeek = weekEl ? weekEl.dataset.week : "";
    var reported = load(REPORTED, {});
    var thanks = function (btn) {
      btn.hidden = true;
      btn.parentNode.querySelector("[data-report-status]").textContent = "Thanks, we'll check it.";
    };
    all("[data-report]", reportList).forEach(function (btn) {
      if (reported[btn.dataset.report] === reportWeek) thanks(btn);
      btn.addEventListener("click", function () {
        var store = btn.dataset.report, status = btn.parentNode.querySelector("[data-report-status]");
        btn.disabled = true;
        status.textContent = "Sending\u2026";
        fetch(reportList.dataset.reportUrl, { method: "POST", headers: { "content-type": "text/plain" }, body: JSON.stringify({ store: store, about: "flyer" }) })
          .then(function (r) {
            if (!r.ok) throw new Error(r.status);
            reported[store] = reportWeek;
            save(REPORTED, reported);
            thanks(btn);
            track("Reported Flyer Status", { store: store });
          })
          .catch(function () {
            btn.disabled = false;
            status.textContent = "Couldn't send that. Try again in a bit.";
          });
      });
    });
  }

  // Dates: hide expired content and show "ending soon" against today in Seattle.
  var today = new Intl.DateTimeFormat("en-CA", { timeZone: "America/Los_Angeles" }).format(new Date());
  function daysUntil(iso) { return Math.round((Date.parse(iso + "T00:00:00Z") - Date.parse(today + "T00:00:00Z")) / 86400000); }
  all("[data-expired-after]").forEach(function (el) { el.hidden = !(today > el.dataset.expiredAfter); });

  // "Fresh off the press" on This week, once per week until dismissed (Moments.swift
  // EditionBanner). The "next edition" and "sales have ended" notes are gone (2026-11-05):
  // stores update on their own days, so each row says when it ends instead.
  var edition = document.querySelector("[data-edition]");
  if (edition) {
    var SEEN = "sgd.seenEdition";
    var fresh = edition.querySelector("[data-edition-fresh]");
    if (fresh && load(SEEN, "") !== edition.dataset.week) fresh.hidden = false;
    var dismiss = edition.querySelector("[data-edition-dismiss]");
    if (dismiss) dismiss.addEventListener("click", function () {
      save(SEEN, edition.dataset.week);
      fresh.hidden = true;
      var next = document.querySelector("#h-best");
      if (next) { next.setAttribute("tabindex", "-1"); next.focus(); }
    });
  }

  // When each deal ends, counted from today in Seattle, as the app says it: a red "Ends today"
  // or "Ends tomorrow" badge, a gray "Ended", or "Through Sat" in the details. The build writes
  // the same words for its own day; this keeps a cached page right.
  var ABBR = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
  var MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  var CLOCK = '<svg class="ic ic-clock" viewBox="0 0 16 16" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="8" cy="8" r="6.3"/><path d="M8 4.6V8l2.4 1.6"/></svg>';
  all(".deal[data-ends]").forEach(function (row) {
    var d = row.dataset.ends, left = daysUntil(d) + 1;
    var word = left <= 0 ? "Ended" : left === 1 ? "Ends today" : left === 2 ? "Ends tomorrow" : "";
    var b = row.querySelector("[data-ends-badge]"), det = row.querySelector("[data-ends-detail]");
    if (b) {
      b.innerHTML = word ? '<span class="badge tone-' + (left <= 0 ? "neutral" : "bad") + '">' + CLOCK + word + "</span>" : "";
      b.hidden = !word;
    }
    if (det) {
      var dt = new Date(d + "T12:00:00Z");
      det.textContent = word ? "" : (det.hasAttribute("data-sep") ? " \u00b7 " : "") + "Through " + (left <= 7 ? ABBR[dt.getUTCDay()] : MON[dt.getUTCMonth()] + " " + dt.getUTCDate());
      det.hidden = !!word;
    }
    row.classList.toggle("deal-ended", left <= 0);
  });

  // Store pages: "3 days left" on the weekly ad, counted again here in case the page is old.
  all("[data-days-left]").forEach(function (el) {
    var left = daysUntil(el.dataset.daysLeft) + 1;
    if (left < 1) { el.hidden = true; return; }
    el.textContent = " \u00b7 " + (left === 1 ? "Ends today" : left + " days left");
  });

  // This week's season card: the X hides it for this season, as in the app. The buddy in the
  // top bar still opens the season's page.
  var hiddenSeasons = load("sgd.hiddenSeasons", []);
  all("[data-season-card]").forEach(function (card) {
    var id = card.dataset.seasonCard;
    if (hiddenSeasons.indexOf(id) >= 0) { card.hidden = true; return; }
    var x = card.querySelector("[data-season-hide]");
    if (x) x.addEventListener("click", function () {
      hiddenSeasons.push(id);
      save("sgd.hiddenSeasons", hiddenSeasons);
      card.hidden = true;
      var next = document.querySelector("#h-best");
      if (next) { next.setAttribute("tabindex", "-1"); next.focus(); }
    });
  });

  // Store pages: the about text shows three lines, with "Read more" when there's more.
  all("[data-clamp]").forEach(function (p) {
    var btn = p.parentNode.querySelector("[data-clamp-toggle]");
    if (!btn || p.scrollHeight <= p.clientHeight + 2) return;
    btn.hidden = false;
    btn.addEventListener("click", function () {
      var open = btn.getAttribute("aria-expanded") !== "true";
      p.classList.toggle("open", open);
      btn.setAttribute("aria-expanded", open ? "true" : "false");
      btn.textContent = open ? "Read less" : "Read more";
    });
  });
  var ending = document.querySelector("[data-ending]");
  function showEnding() {
    if (!ending) return;
    var shown = 0;
    all("[data-ends]", ending).forEach(function (li) {
      var d = daysUntil(li.dataset.ends);
      var ok = d >= 0 && d <= 2 && enoughLeft(li.dataset.ends) && shown < 8 && !(vegOnly && li.dataset.veg === "0") && !(storeSel && storeSel.value && li.dataset.store !== storeSel.value);
      li.hidden = !ok;
      if (ok) {
        shown++;
        li.querySelector("[data-ends-label]").textContent = d === 0 ? "ends today" : d === 1 ? "ends tomorrow" : "ends in 2 days";
      }
    });
    ending.hidden = shown === 0;
  }

  apply();
})();

// About page: turn Amplitude off (or back on) in this browser.
(function () {
  var btn = document.querySelector("[data-analytics-toggle]");
  var state = document.querySelector("[data-analytics-state]");
  if (!btn) return;
  function off() { try { return localStorage.getItem("sgd.analyticsOff") === "true"; } catch (e) { return false; } }
  function show() {
    var gpc = navigator.globalPrivacyControl === true || navigator.doNotTrack === "1";
    btn.textContent = off() ? "Turn analytics back on in this browser" : "Turn off analytics in this browser";
    if (state) state.textContent = gpc ? "(already off: your browser asks sites not to track)" : off() ? "(off)" : "";
  }
  btn.addEventListener("click", function () {
    try { localStorage.setItem("sgd.analyticsOff", off() ? "false" : "true"); } catch (e) {}
    show();
    if (off()) location.reload();
  });
  show();
})();

// Copy buttons (the address on the AI assistants page): copy data-copy, and say so in the
// status next to the button, which screen readers announce.
(function () {
  document.addEventListener("click", function (e) {
    var btn = e.target.closest && e.target.closest("[data-copy]");
    if (!btn) return;
    var text = btn.getAttribute("data-copy");
    var status = btn.parentNode.querySelector("[data-copy-status]");
    function say(t) { if (status) { status.textContent = t; clearTimeout(status._t); status._t = setTimeout(function () { status.textContent = ""; }, 4000); } }
    function fallback() {
      var ta = document.createElement("textarea");
      ta.value = text; ta.setAttribute("readonly", ""); ta.style.position = "fixed"; ta.style.opacity = "0";
      document.body.appendChild(ta); ta.select();
      try { document.execCommand("copy"); say("Copied"); } catch (err) { say("Couldn't copy here. Select the address and copy it yourself."); }
      document.body.removeChild(ta);
    }
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(function () { say("Copied"); }, fallback);
    else fallback();
  });
})();

// Your stores on the AI assistants page: ticking stores adds them to the server's address
// (?stores=a,b), in the Add to Claude link, the address shown and its Copy button. The server
// keeps nothing, so the address is how it knows. Starts from this site's Your stores
// (sgd.stores) when there are any.
(function () {
  var box = document.querySelector("[data-mcp-stores]");
  var code = document.querySelector("[data-mcp-address]");
  if (!box || !code) return;
  var base = code.getAttribute("data-mcp-address");
  var add = document.querySelector("[data-mcp-add]");
  var copy = document.querySelector(".mcp-addr [data-copy]");
  var inputs = box.querySelectorAll("input[type=checkbox]");
  var saved = [];
  try { saved = JSON.parse(localStorage.getItem("sgd.stores") || "[]"); } catch (e) { saved = []; }
  if (!Array.isArray(saved)) saved = [];
  function update() {
    var ids = [];
    for (var i = 0; i < inputs.length; i++) if (inputs[i].checked) ids.push(inputs[i].value);
    var address = ids.length ? base + "/?stores=" + ids.join(",") : base;
    code.textContent = address;
    if (copy) copy.setAttribute("data-copy", address);
    if (add) add.href = "https://claude.ai/customize/connectors?modal=add-custom-connector&connectorName=" + encodeURIComponent(add.getAttribute("data-mcp-name") || "").replace(/%20/g, "+") + "&connectorUrl=" + encodeURIComponent(address);
  }
  for (var i = 0; i < inputs.length; i++) {
    if (saved.indexOf(inputs[i].value) !== -1) inputs[i].checked = true;
    inputs[i].addEventListener("change", update);
  }
  update();
})();

// The app banner (build.mjs, .app-banner): only on iPhones and iPads, since that's where the
// app runs, and only until someone closes it. iPads say they're Macs, so check for touch too.
(function () {
  var banner = document.querySelector("[data-app-banner]");
  if (!banner) return;
  var ua = navigator.userAgent;
  var ios = /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
  var closed = false;
  try { closed = localStorage.getItem("sgd.appBanner") === "closed"; } catch (e) {}
  if (!ios || closed) return;
  banner.hidden = false;
  banner.querySelector("[data-app-banner-close]").addEventListener("click", function () {
    banner.hidden = true;
    try { localStorage.setItem("sgd.appBanner", "closed"); } catch (e) {}
  });
})();
