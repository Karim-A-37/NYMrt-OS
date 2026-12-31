"use strict";

function toast(msg) {
  document.getElementById("toast").textContent = msg;
}

function decodeBase64Url(str) {
  const padded = str.replace(/-/g, "+").replace(/_/g, "/").padEnd(Math.ceil(str.length / 4) * 4, "=");
  return atob(padded);
}

function toCurl(req) {
  const hdrs = (req.headers || [])
    .filter((h) => !["host", "content-length"].includes(h.name.toLowerCase()))
    .map((h) => `-H '${h.name}: ${String(h.value).replace(/'/g, "'\\''")}'`)
    .join(" ");
  return `curl -sk -X ${req.method} ${hdrs} '${req.url}'`;
}

function render(state) {
  const f = state.findings || {};
  document.getElementById("secretsList").textContent = (f.secrets || []).join("\n") || "None yet.";
  document.getElementById("endpointsList").textContent = (f.endpoints || []).join("\n") || "None yet.";
  document.getElementById("domList").textContent = (f.domNotes || []).join("\n") || "None yet.";

  const hdrBox = document.getElementById("headersList");
  hdrBox.innerHTML = "";
  for (const audit of (state.headerAudits || []).slice(0, 12)) {
    const card = document.createElement("div");
    card.className = "card";
    const t = document.createElement("div");
    t.className = "card-title";
    t.textContent = `[${audit.time}] ${audit.url}`;
    const body = document.createElement("div");
    body.textContent = audit.issues.length ? audit.issues.join(" | ") : "All checked headers OK";
    card.appendChild(t);
    card.appendChild(body);
    hdrBox.appendChild(card);
  }

  const reqBox = document.getElementById("reqsList");
  reqBox.innerHTML = "";
  for (const req of (state.requests || []).slice(0, 15)) {
    const card = document.createElement("div");
    card.className = "card";
    const t = document.createElement("div");
    t.className = "card-title";
    t.textContent = `${req.method} ${req.url}`;
    const row = document.createElement("div");
    row.className = "copy-row";
    const bCurl = document.createElement("button");
    bCurl.textContent = "Copy curl";
    bCurl.onclick = () => { navigator.clipboard.writeText(toCurl(req)); toast("Copied curl"); };
    const bFfuf = document.createElement("button");
    bFfuf.textContent = "Copy ffuf";
    bFfuf.onclick = () => { navigator.clipboard.writeText(`ffuf -u '${req.url.replace(/\/$/, "")}/FUZZ' -w /usr/share/wordlists/seclists/Discovery/Web-Content/common.txt`); toast("Copied ffuf"); };
    row.appendChild(bCurl);
    row.appendChild(bFfuf);
    card.appendChild(t);
    card.appendChild(row);
    reqBox.appendChild(card);
  }
}

async function refresh() {
  const res = await browser.runtime.sendMessage({ type: "get_state" });
  if (res && res.ok) render(res.state);
}

document.querySelectorAll(".tab").forEach((btn) => {
  btn.addEventListener("click", () => {
    document.querySelectorAll(".tab, .panel").forEach((el) => el.classList.remove("active"));
    btn.classList.add("active");
    document.getElementById(`tab-${btn.dataset.tab}`).classList.add("active");
  });
});

document.getElementById("decodeJwtBtn").addEventListener("click", () => {
  const raw = document.getElementById("jwtInput").value.trim();
  const parts = raw.split(".");
  if (parts.length < 2) {
    document.getElementById("jwtOut").textContent = "Invalid JWT format";
    return;
  }
  try {
    const hdr = JSON.stringify(JSON.parse(decodeBase64Url(parts[0])), null, 2);
    const pay = JSON.stringify(JSON.parse(decodeBase64Url(parts[1])), null, 2);
    document.getElementById("jwtOut").textContent = `HEADER:\n${hdr}\n\nPAYLOAD:\n${pay}`;
  } catch (e) {
    document.getElementById("jwtOut").textContent = `Decode error: ${e}`;
  }
});

document.getElementById("refreshBtn").addEventListener("click", refresh);
document.getElementById("exportBtn").addEventListener("click", async () => {
  const res = await browser.runtime.sendMessage({ type: "export_findings" });
  toast(res && res.ok ? `Exported ${res.count} items to ${res.path}` : "Export failed");
});

refresh();
