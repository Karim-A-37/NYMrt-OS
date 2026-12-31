"use strict";

function setStatus(msg) {
  document.getElementById("statusMsg").textContent = msg;
}

function render(state) {
  const badge = document.getElementById("proxyBadge");
  badge.textContent = (state.proxyMode || "auto").toUpperCase();
  document.querySelectorAll("[data-proxy]").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.proxy === state.proxyMode);
  });
  document.getElementById("customProxy").value = state.customProxy || "127.0.0.1:8080";
  document.getElementById("targetInput").value = state.target || "";
  document.getElementById("scopeToggle").checked = Boolean(state.scopeGuard);

  const h = state.proxyHealth || {};
  document.getElementById("healthText").textContent =
    `:8080 ${h.port_8080 ? "UP" : "down"} | :8081 ${h.port_8081 ? "UP" : "down"} | Tor:9050 ${h.port_9050 ? "UP" : "down"}`;

  if (state.customHeaders && state.customHeaders[0]) {
    document.getElementById("hdrName").value = state.customHeaders[0].name || "";
    document.getElementById("hdrVal").value = state.customHeaders[0].value || "";
  }
}

async function load() {
  const res = await browser.runtime.sendMessage({ type: "get_state" });
  if (res && res.ok) render(res.state);
}

document.querySelectorAll("[data-proxy]").forEach((btn) => {
  btn.addEventListener("click", async () => {
    const customProxy = document.getElementById("customProxy").value.trim();
    const res = await browser.runtime.sendMessage({ type: "set_proxy", mode: btn.dataset.proxy, customProxy });
    if (res && res.ok) render(res.state);
    setStatus(`Proxy -> ${btn.dataset.proxy}`);
  });
});

document.querySelectorAll("[data-role]").forEach((btn) => {
  btn.addEventListener("click", async () => {
    await browser.runtime.sendMessage({ type: "open_container", role: btn.dataset.role });
    window.close();
  });
});

async function updateScope() {
  const target = document.getElementById("targetInput").value.trim();
  const enabled = document.getElementById("scopeToggle").checked;
  const res = await browser.runtime.sendMessage({ type: "set_scope", target, enabled });
  if (res && res.ok) render(res.state);
  setStatus(enabled ? `Scope locked: ${target || "none"}` : "Scope guard unlocked");
}
document.getElementById("scopeToggle").addEventListener("change", updateScope);
document.getElementById("targetInput").addEventListener("change", updateScope);

document.getElementById("saveHdr").addEventListener("click", async () => {
  const name = document.getElementById("hdrName").value.trim();
  const value = document.getElementById("hdrVal").value.trim();
  const headers = name ? [{ name, value }] : [];
  await browser.runtime.sendMessage({ type: "set_headers", headers });
  setStatus(name ? `Injected ${name}` : "Cleared custom header");
});

document.getElementById("openSidebar").addEventListener("click", async () => {
  await browser.runtime.sendMessage({ type: "open_sidebar" });
  window.close();
});

document.getElementById("burnBtn").addEventListener("click", async () => {
  const res = await browser.runtime.sendMessage({ type: "burn_session" });
  if (res && res.ok) setStatus("Session burned & UA rotated");
});

load();
