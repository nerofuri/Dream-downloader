/* ParcelTrace — demo multi-carrier package tracking.
   All data lives in localStorage. No real carrier APIs are contacted. */

(() => {
  "use strict";

  const STORE_KEY = "parceltrace.packages.v1";

  // ---- Carriers -------------------------------------------------------------
  const CARRIERS = {
    fedex:     { name: "FedEx",      color: "#4d148c", prefix: "FX", numLen: 12 },
    amazon:    { name: "Amazon",     color: "#ff9900", prefix: "TBA", numLen: 12 },
    aliexpress:{ name: "AliExpress", color: "#e62e04", prefix: "LP", suffix: "CN", numLen: 9 },
    ebay:      { name: "eBay",       color: "#0064d2", prefix: "EB", numLen: 12 },
    ups:       { name: "UPS",        color: "#8a6d3b", prefix: "1Z", numLen: 16 },
    usps:      { name: "USPS",       color: "#333f9e", prefix: "94", numLen: 20 },
    royalmail: { name: "Royal Mail", color: "#c8102e", prefix: "RM", suffix: "GB", numLen: 9 },
  };

  // ---- Status pipeline ------------------------------------------------------
  // ordered stages used for the progress bar
  const STAGES = ["Label Created", "In Transit", "Out for Delivery", "Delivered"];

  // full set of statuses selectable in the admin panel
  const STATUSES = [
    { key: "Label Created",    stage: 0, cls: "s-info" },
    { key: "Picked Up",        stage: 1, cls: "s-transit" },
    { key: "In Transit",       stage: 1, cls: "s-transit" },
    { key: "Arrived at Facility", stage: 1, cls: "s-transit" },
    { key: "Customs Clearance",stage: 1, cls: "s-transit" },
    { key: "Out for Delivery", stage: 2, cls: "s-out" },
    { key: "Delivered",        stage: 3, cls: "s-delivered" },
    { key: "Delivery Exception", stage: 1, cls: "s-exception" },
  ];
  const statusMeta = (k) => STATUSES.find((s) => s.key === k) || STATUSES[0];

  // ---- Storage --------------------------------------------------------------
  const load = () => {
    try { return JSON.parse(localStorage.getItem(STORE_KEY)) || []; }
    catch { return []; }
  };
  const save = (list) => localStorage.setItem(STORE_KEY, JSON.stringify(list));

  const findPkg = (num) =>
    load().find((p) => p.number.toLowerCase() === String(num).trim().toLowerCase());

  // ---- Helpers --------------------------------------------------------------
  const $ = (sel, root = document) => root.querySelector(sel);
  const rnd = (n) => Math.floor(Math.random() * n);
  const digits = (n) => Array.from({ length: n }, () => rnd(10)).join("");

  function genNumber(carrierKey) {
    const c = CARRIERS[carrierKey];
    const core = digits(c.numLen);
    return `${c.prefix || ""}${core}${c.suffix || ""}`;
  }

  function detectCarrier(num) {
    const n = String(num).trim().toUpperCase();
    for (const [key, c] of Object.entries(CARRIERS)) {
      if (c.prefix && n.startsWith(c.prefix)) {
        if (!c.suffix || n.endsWith(c.suffix)) return key;
      }
    }
    return null;
  }

  function fmtDate(iso) {
    const d = new Date(iso);
    return d.toLocaleString(undefined, {
      month: "short", day: "numeric", year: "numeric",
      hour: "2-digit", minute: "2-digit",
    });
  }

  function fmtDay(iso) {
    return new Date(iso).toLocaleDateString(undefined, {
      weekday: "short", month: "short", day: "numeric",
    });
  }

  let toastTimer;
  function toast(msg) {
    const t = $("#toast");
    t.textContent = msg;
    t.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => (t.hidden = true), 2600);
  }

  // ---- Package operations ---------------------------------------------------
  function createPackage({ carrier, origin, destination, number }) {
    const list = load();
    const num = (number && number.trim()) || genNumber(carrier);
    if (findPkg(num)) { toast("That tracking number already exists."); return null; }
    const now = new Date();
    const eta = new Date(now.getTime() + (5 + rnd(9)) * 864e5);
    const pkg = {
      number: num,
      carrier,
      origin: origin || "—",
      destination: destination || "—",
      eta: eta.toISOString(),
      events: [{
        status: "Label Created",
        location: origin || "Origin facility",
        note: "Shipping label created. Awaiting carrier pickup.",
        time: now.toISOString(),
      }],
    };
    list.unshift(pkg);
    save(list);
    return pkg;
  }

  function addUpdate(number, { status, location, note }) {
    const list = load();
    const pkg = list.find((p) => p.number === number);
    if (!pkg) return false;
    pkg.events.unshift({
      status,
      location: location || "—",
      note: note || "",
      time: new Date().toISOString(),
    });
    save(list);
    return true;
  }

  function deletePackage(number) {
    save(load().filter((p) => p.number !== number));
  }

  const currentStatus = (pkg) => pkg.events[0]?.status || "Label Created";

  // ---- Rendering: track result ---------------------------------------------
  function carrierBadge(carrierKey, mini = false) {
    const c = CARRIERS[carrierKey] || { name: "Other", color: "#607089" };
    const letter = c.name[0];
    const cls = mini ? "badge-mini" : "carrier-badge";
    return `<span class="${cls}" style="background:${c.color}">${letter}</span>`;
  }

  function renderResult(num) {
    const box = $("#track-result");
    const empty = $("#track-empty");
    const pkg = findPkg(num);

    if (!pkg) {
      empty.hidden = true;
      box.hidden = false;
      box.innerHTML = `
        <div class="notfound">
          <div class="big">🔍</div>
          <h3>No package found</h3>
          <p class="muted">We couldn't find <strong>${escapeHtml(num)}</strong>.
          Check the number, or create it in the <button class="linklike" data-nav="admin">Manage</button> tab.</p>
        </div>`;
      wireNav(box);
      return;
    }

    const c = CARRIERS[pkg.carrier] || { name: "Other", color: "#607089" };
    const status = currentStatus(pkg);
    const sm = statusMeta(status);
    const delivered = status === "Delivered";

    const steps = STAGES.map((label, i) => {
      const done = i < sm.stage || (delivered && i <= sm.stage);
      const current = i === sm.stage && !delivered;
      const isDoneDelivered = delivered && i === sm.stage;
      const cls = done || isDoneDelivered ? "done" : current ? "current" : "";
      return `<div class="progress-step ${cls}">
        <div class="progress-node"></div>
        <div class="progress-label">${label}</div>
      </div>`;
    }).join("");

    const events = pkg.events.map((e) => `
      <div class="event">
        <div class="event-dot"></div>
        <div class="event-body">
          <div class="event-status">${escapeHtml(e.status)}</div>
          <div class="event-loc">${escapeHtml(e.location)}</div>
          <div class="event-time">${fmtDate(e.time)}</div>
          ${e.note ? `<div class="event-note">${escapeHtml(e.note)}</div>` : ""}
        </div>
      </div>`).join("");

    empty.hidden = true;
    box.hidden = false;
    box.innerHTML = `
      <div class="result-card">
        <div class="result-head">
          <div class="result-carrier">
            ${carrierBadge(pkg.carrier)}
            <div>
              <div>${c.name}</div>
              <div class="num">Tracking # <strong>${escapeHtml(pkg.number)}</strong></div>
            </div>
          </div>
          <div class="status-pill ${sm.cls}"><span class="dot"></span>${escapeHtml(status)}</div>
        </div>

        <div class="result-meta">
          <div class="meta-item"><div class="label">From</div><div class="value">${escapeHtml(pkg.origin)}</div></div>
          <div class="meta-item"><div class="label">To</div><div class="value">${escapeHtml(pkg.destination)}</div></div>
          <div class="meta-item"><div class="label">${delivered ? "Delivered" : "Estimated delivery"}</div>
            <div class="value">${delivered ? fmtDay(pkg.events[0].time) : fmtDay(pkg.eta)}</div></div>
        </div>

        <div class="progress"><div class="progress-track">${steps}</div></div>

        <div class="timeline">
          <h3>Tracking history</h3>
          ${events}
        </div>
      </div>`;
  }

  // ---- Rendering: carrier chips (empty state) -------------------------------
  function renderChips() {
    $("#carrier-chips").innerHTML = Object.entries(CARRIERS).map(([k, c]) =>
      `<span class="carrier-chip">${carrierBadge(k, true)}${c.name}</span>`
    ).join("");
  }

  // ---- Rendering: admin -----------------------------------------------------
  function fillCarrierSelect() {
    $("#c-carrier").innerHTML = Object.entries(CARRIERS)
      .map(([k, c]) => `<option value="${k}">${c.name}</option>`).join("");
    $("#u-status").innerHTML = STATUSES
      .map((s) => `<option value="${s.key}">${s.key}</option>`).join("");
  }

  function refreshPackageSelect() {
    const list = load();
    const sel = $("#u-package");
    if (!list.length) {
      sel.innerHTML = `<option value="">No packages yet</option>`;
      return;
    }
    sel.innerHTML = list.map((p) =>
      `<option value="${p.number}">${p.number} — ${(CARRIERS[p.carrier]||{}).name || "Other"} (${currentStatus(p)})</option>`
    ).join("");
  }

  function renderPackageList() {
    const list = load();
    const box = $("#package-list");
    if (!list.length) {
      box.innerHTML = `<p class="empty-note">No packages yet. Create one above or load sample data.</p>`;
      return;
    }
    box.innerHTML = list.map((p) => {
      const sm = statusMeta(currentStatus(p));
      const c = CARRIERS[p.carrier] || { name: "Other" };
      return `<div class="pkg">
        <div class="pkg-main">
          ${carrierBadge(p.carrier)}
          <div class="pkg-info">
            <div class="pkg-num">${escapeHtml(p.number)}</div>
            <div class="pkg-route">${c.name} · ${escapeHtml(p.origin)} → ${escapeHtml(p.destination)}</div>
          </div>
        </div>
        <div class="pkg-actions">
          <span class="status-pill ${sm.cls}"><span class="dot"></span>${escapeHtml(currentStatus(p))}</span>
          <button class="btn btn-ghost btn-sm" data-track="${escapeHtml(p.number)}">View</button>
          <button class="btn btn-danger btn-sm" data-del="${escapeHtml(p.number)}">Delete</button>
        </div>
      </div>`;
    }).join("");
  }

  function refreshAdmin() {
    refreshPackageSelect();
    renderPackageList();
  }

  // ---- Sample data ----------------------------------------------------------
  function seed() {
    const samples = [
      { carrier: "aliexpress", origin: "Shenzhen, CN", destination: "Manchester, GB",
        flow: ["Picked Up", "In Transit", "Customs Clearance", "In Transit"] },
      { carrier: "fedex", origin: "Memphis, US", destination: "Toronto, CA",
        flow: ["Picked Up", "In Transit", "Out for Delivery", "Delivered"] },
      { carrier: "amazon", origin: "Leipzig, DE", destination: "Paris, FR",
        flow: ["Picked Up", "Out for Delivery"] },
    ];
    samples.forEach((s, idx) => {
      const pkg = createPackage(s);
      if (!pkg) return;
      const locs = [s.origin, "Regional hub", "International gateway", s.destination];
      s.flow.forEach((status, i) => {
        // backdate events so history looks realistic
        const list = load();
        const p = list.find((x) => x.number === pkg.number);
        p.events.unshift({
          status,
          location: locs[Math.min(i + 1, locs.length - 1)],
          note: "",
          time: new Date(Date.now() - (s.flow.length - i) * 18e6 - idx * 4e6).toISOString(),
        });
        save(list);
      });
    });
    toast("Sample packages loaded.");
  }

  // ---- Navigation -----------------------------------------------------------
  function show(view) {
    $("#view-track").hidden = view !== "track";
    $("#view-admin").hidden = view !== "admin";
    document.querySelectorAll(".nav-link").forEach((b) =>
      b.classList.toggle("is-active", b.dataset.nav === view));
    if (view === "admin") refreshAdmin();
    window.scrollTo({ top: 0 });
  }

  function wireNav(root = document) {
    root.querySelectorAll("[data-nav]").forEach((el) => {
      if (el.__wired) return;
      el.__wired = true;
      el.addEventListener("click", (e) => { e.preventDefault(); show(el.dataset.nav); });
    });
  }

  // ---- Security -------------------------------------------------------------
  function escapeHtml(s) {
    return String(s).replace(/[&<>"']/g, (m) => (
      { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[m]
    ));
  }

  // ---- Init -----------------------------------------------------------------
  function init() {
    renderChips();
    fillCarrierSelect();
    wireNav();

    // Track form
    $("#track-form").addEventListener("submit", (e) => {
      e.preventDefault();
      const val = $("#track-input").value.trim();
      if (!val) return;
      renderResult(val);
    });

    // Demo fill: pick an existing package or seed one
    $("#demo-fill").addEventListener("click", () => {
      let list = load();
      if (!list.length) { seed(); list = load(); }
      $("#track-input").value = list[0].number;
      renderResult(list[0].number);
    });

    // Create form
    $("#create-form").addEventListener("submit", (e) => {
      e.preventDefault();
      const pkg = createPackage({
        carrier: $("#c-carrier").value,
        origin: $("#c-origin").value.trim(),
        destination: $("#c-dest").value.trim(),
        number: $("#c-number").value.trim(),
      });
      if (!pkg) return;
      $("#create-form").reset();
      refreshAdmin();
      toast(`Package created: ${pkg.number}`);
    });

    // Update form
    $("#update-form").addEventListener("submit", (e) => {
      e.preventDefault();
      const number = $("#u-package").value;
      if (!number) { toast("Create a package first."); return; }
      addUpdate(number, {
        status: $("#u-status").value,
        location: $("#u-location").value.trim(),
        note: $("#u-note").value.trim(),
      });
      $("#u-location").value = "";
      $("#u-note").value = "";
      refreshAdmin();
      toast("Tracking update added.");
    });

    // Seed button
    $("#seed-btn").addEventListener("click", () => { seed(); refreshAdmin(); });

    // Delegated actions in package list
    $("#package-list").addEventListener("click", (e) => {
      const del = e.target.closest("[data-del]");
      const view = e.target.closest("[data-track]");
      if (del) {
        deletePackage(del.dataset.del);
        refreshAdmin();
        toast("Package deleted.");
      } else if (view) {
        $("#track-input").value = view.dataset.track;
        show("track");
        renderResult(view.dataset.track);
      }
    });

    // Deep link: ?track=NUMBER
    const params = new URLSearchParams(location.search);
    if (params.get("track")) {
      $("#track-input").value = params.get("track");
      renderResult(params.get("track"));
    }
  }

  document.addEventListener("DOMContentLoaded", init);
})();
