// "Get in touch" (/contact/, contactPage in build.mjs): sends the form to the MCP Worker's
// /contact (mcp/src/contact.js), which files it in Jira. Analytics get the kind of message and
// whether an email or store was given, never the words or the address.
(function () {
  var form = document.querySelector("[data-contact]");
  if (!form) return;
  var kind = form.elements.kind, store = form.elements.store, note = form.elements.note, email = form.elements.email;
  var error = form.querySelector("[data-contact-error]");
  var send = form.querySelector("[data-contact-send]");
  var done = document.querySelector("[data-contact-done]");
  function track(name, props) {
    document.dispatchEvent(new CustomEvent("sgd:track", { detail: { name: name, props: props || {} } }));
  }

  // ?kind=price&store=hmart picks the menu and the store.
  var q = new URLSearchParams(location.search);
  if (q.get("kind") && kind.querySelector('option[value="' + q.get("kind").replace(/[^a-z]/g, "") + '"]')) kind.value = q.get("kind");
  if (q.get("store") && store.querySelector('option[value="' + q.get("store").replace(/[^a-z0-9-]/g, "") + '"]')) store.value = q.get("store");

  function showError(text, field) {
    error.textContent = text;
    if (field) { field.setAttribute("aria-invalid", "true"); field.focus(); }
  }
  [note, email].forEach(function (f) { f.addEventListener("input", function () { f.removeAttribute("aria-invalid"); }); });

  form.addEventListener("submit", function (e) {
    e.preventDefault();
    error.textContent = "";
    var text = note.value.trim();
    if (!text) return showError("Write a few words in your message.", note);
    if (email.value.trim() && !email.checkValidity()) return showError("That email doesn't look right. Check it, or leave it empty.", email);
    var body = { kind: kind.value, note: text, page: q.get("from") || "/contact/", website: form.elements.website.value };
    if (store.value) body.store = store.value;
    if (email.value.trim()) body.email = email.value.trim();
    send.disabled = true;
    send.textContent = "Sending…";
    var props = { message_kind: kind.value, has_email: !!body.email, has_store: !!body.store };
    fetch(form.dataset.contactUrl, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) })
      .then(function (r) { return r.json().catch(function () { return {}; }).then(function (j) { return { ok: r.ok, j: j }; }); })
      .then(function (res) {
        if (!res.ok) throw new Error(res.j.error || "");
        track("Sent Contact Message", props);
        form.hidden = true;
        if (body.email) done.querySelector("[data-contact-done-line]").textContent = "You'll get an answer at the address you gave.";
        done.hidden = false;
        done.focus();
      })
      .catch(function (err) {
        track("Failed Contact Message", { message_kind: kind.value, reason: navigator.onLine === false ? "offline" : "error" });
        showError(navigator.onLine === false
          ? "You're offline. Your message is still here: send it again once you're connected."
          : (err && err.message) || "Sending isn't working right now. Please email hello@seattlegrocery.deals instead.");
      })
      .then(function () { send.disabled = false; send.textContent = "Send"; });
  });
})();
