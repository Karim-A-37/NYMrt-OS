"use strict";

let catalog = { default_engine: "duckduckgo", engines: [], dorks: [] };
let activeTarget = "";
let activeCat = "osint";
const selected = new Set(["duckduckgo", "shodan", "crtsh"]);

function buildUrl(engine, q) {
  return engine.url.replace("{q}", encodeURIComponent(q));
}

function renderDorks() {
  const row = document.getElementById("dorkButtons");
  row.innerHTML = "";
  for (const d of catalog.dorks || []) {
    const btn = document.createElement("button");
    btn.className = "chip";
    btn.type = "button";
    btn.textContent = d.label;
    btn.onclick = () => {
      const tgt = activeTarget || "example.com";
      document.getElementById("queryInput").value = d.template.replace(/\{t\}/g, tgt);
      document.getElementById("queryInput").focus();
    };
    row.appendChild(btn);
  }
}

function renderGrid() {
  const grid = document.getElementById("engineGrid");
  grid.innerHTML = "";
  const list = activeCat === "all"
    ? catalog.engines
    : catalog.engines.filter((e) => e.category === activeCat);

  for (const e of list) {
    const card = document.createElement("div");
    card.className = "engine-card";

    const top = document.createElement("div");
    top.className = "ec-top";

    const left = document.createElement("label");
    left.style.display = "flex";
    left.style.gap = "6px";
    left.style.alignItems = "center";
    const cb = document.createElement("input");
    cb.type = "checkbox";
    cb.checked = selected.has(e.id);
    cb.onchange = () => { cb.checked ? selected.add(e.id) : selected.delete(e.id); };

    const name = document.createElement("span");
    name.className = "ec-name";
    name.textContent = e.name;
    name.onclick = (ev) => {
      ev.preventDefault();
      const q = document.getElementById("queryInput").value.trim() || activeTarget || "";
      if (q) location.href = buildUrl(e, q);
      else document.getElementById("queryInput").value = `${e.bang} `;
    };
    left.appendChild(cb);
    left.appendChild(name);

    const bang = document.createElement("span");
    bang.className = "ec-bang";
    bang.textContent = e.bang;

    top.appendChild(left);
    top.appendChild(bang);

    const reg = document.createElement("div");
    reg.className = "ec-reg";
    reg.textContent = e.region;

    card.appendChild(top);
    card.appendChild(reg);
    grid.appendChild(card);
  }
}

document.getElementById("searchForm").addEventListener("submit", (ev) => {
  ev.preventDefault();
  const raw = document.getElementById("queryInput").value.trim();
  if (!raw) return;
  if (raw.startsWith("@")) {
    const [bang, ...rest] = raw.split(/\s+/);
    const eng = catalog.engines.find((e) => e.bang.toLowerCase() === bang.toLowerCase());
    if (eng) {
      location.href = buildUrl(eng, rest.join(" "));
      return;
    }
  }
  const def = catalog.engines.find((e) => e.id === catalog.default_engine) || catalog.engines[0];
  if (def) location.href = buildUrl(def, raw);
});

document.getElementById("fanoutBtn").addEventListener("click", async () => {
  const q = document.getElementById("queryInput").value.trim() || activeTarget;
  if (!q) return;
  const urls = catalog.engines
    .filter((e) => selected.has(e.id))
    .map((e) => buildUrl(e, q));
  if (urls.length) {
    await browser.runtime.sendMessage({ type: "fanout_search", urls });
  }
});

document.querySelectorAll(".cat").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".cat").forEach((b) => b.classList.remove("active"));
    btn.classList.add("active");
    activeCat = btn.dataset.cat;
    renderGrid();
  });
});

async function init() {
  const res = await browser.runtime.sendMessage({ type: "get_state" });
  if (res && res.ok) {
    catalog = res.enginesCatalog || catalog;
    activeTarget = (res.state && res.state.target) || "";
    document.getElementById("tgtBadge").textContent = `TGT: ${activeTarget || "none"}`;
  } else {
    const r = await fetch(browser.runtime.getURL("data/engines.json"));
    catalog = await r.json();
  }
  renderDorks();
  renderGrid();
}

init();
