/* NYMrt Red Team Suite — Background Controller */
"use strict";

const ROLE_CONTAINERS = [
  { name: "Admin", color: "red", icon: "fence" },
  { name: "User-A", color: "blue", icon: "fingerprint" },
  { name: "User-B", color: "green", icon: "briefcase" },
  { name: "Unauth", color: "toolbar", icon: "circle" }
];

const USER_AGENTS = [
  "Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0",
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
  "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
];

let enginesCatalog = { default_engine: "duckduckgo", engines: [], dorks: [] };
let state = {
  proxyMode: "auto",       // auto | direct | burp | caido | tor | custom
  customProxy: "127.0.0.1:8080",
  proxyHealth: { port_8080: false, port_8081: false, port_9050: false, auto_mode: "direct" },
  scopeGuard: false,
  target: "",
  customHeaders: [],       // [{name, value}]
  domHookEnabled: false,
  uaIndex: 0,
  findings: { endpoints: [], urls: [], jwts: [], secrets: [], domNotes: [] },
  headerAudits: [],
  requests: []
};

let nativePort = null;
let pendingNative = [];

function connectNativeHost() {
  try {
    nativePort = browser.runtime.connectNative("nymrt_browser_host");
    nativePort.onMessage.addListener((msg) => {
      const resolver = pendingNative.shift();
      if (resolver) resolver(msg);
    });
    nativePort.onDisconnect.addListener(() => {
      nativePort = null;
      while (pendingNative.length) pendingNative.shift()({ ok: false });
    });
  } catch (_) {
    nativePort = null;
  }
}

function sendNative(payload) {
  return new Promise((resolve) => {
    if (!nativePort) connectNativeHost();
    if (!nativePort) return resolve({ ok: false });
    pendingNative.push(resolve);
    try {
      nativePort.postMessage(payload);
    } catch (_) {
      pendingNative.pop();
      resolve({ ok: false });
    }
  });
}

async function init() {
  try {
    const res = await fetch(browser.runtime.getURL("data/engines.json"));
    enginesCatalog = await res.json();
  } catch (_) {}

  const saved = await browser.storage.local.get("nymrtState");
  if (saved && saved.nymrtState) {
    Object.assign(state, saved.nymrtState);
  }

  await ensureRoleContainers();
  connectNativeHost();
  await refreshProxyHealth();
  await syncTargetFromHost();
  setInterval(refreshProxyHealth, 8000);
}

function savePrefs() {
  browser.storage.local.set({
    nymrtState: {
      proxyMode: state.proxyMode,
      customProxy: state.customProxy,
      scopeGuard: state.scopeGuard,
      target: state.target,
      customHeaders: state.customHeaders,
      domHookEnabled: state.domHookEnabled,
      uaIndex: state.uaIndex
    }
  });
}

async function ensureRoleContainers() {
  if (!browser.contextualIdentities) return;
  const existing = await browser.contextualIdentities.query({});
  const names = new Set(existing.map((c) => c.name));
  for (const role of ROLE_CONTAINERS) {
    if (!names.has(role.name)) {
      await browser.contextualIdentities.create(role).catch(() => {});
    }
  }
}

async function refreshProxyHealth() {
  const res = await sendNative({ cmd: "proxy_health" });
  if (res && res.ok) {
    state.proxyHealth = res;
  }
}

async function syncTargetFromHost() {
  const res = await sendNative({ cmd: "get_target" });
  if (res && res.ok && res.target) {
    state.target = res.target;
  }
}

function parseHostPort(spec) {
  const [host, portStr] = String(spec || "127.0.0.1:8080").split(":");
  return { host: host || "127.0.0.1", port: parseInt(portStr || "8080", 10) || 8080 };
}

function resolveProxy(requestInfo) {
  const url = requestInfo.url || "";
  if (url.startsWith("moz-extension:") || url.startsWith("about:")) {
    return { type: "direct" };
  }
  const mode = state.proxyMode;
  if (mode === "direct") return { type: "direct" };
  if (mode === "burp" || mode === "caido") {
    return { type: "http", host: "127.0.0.1", port: 8080 };
  }
  if (mode === "tor") {
    return { type: "socks", host: "127.0.0.1", port: 9050, proxyDNS: true };
  }
  if (mode === "custom") {
    const hp = parseHostPort(state.customProxy);
    return { type: "http", host: hp.host, port: hp.port };
  }
  // Smart auto-detect
  if (state.proxyHealth.port_8080) {
    return { type: "http", host: "127.0.0.1", port: 8080 };
  }
  if (state.proxyHealth.port_8081) {
    return { type: "http", host: "127.0.0.1", port: 8081 };
  }
  return { type: "direct" };
}

browser.proxy.onRequest.addListener(resolveProxy, { urls: ["<all_urls>"] });

function isInScope(urlStr) {
  if (!state.scopeGuard || !state.target) return true;
  try {
    const host = new URL(urlStr).hostname.toLowerCase();
    const tgt = state.target.toLowerCase().replace(/^https?:\/\//, "").split("/")[0].split(":")[0];
    if (!tgt) return true;
    return host === tgt || host.endsWith("." + tgt) || host === "127.0.0.1" || host === "localhost";
  } catch (_) {
    return true;
  }
}

browser.webRequest.onBeforeSendHeaders.addListener(
  (details) => {
    if (state.scopeGuard && details.type === "main_frame" && !isInScope(details.url)) {
      return { cancel: true };
    }

    const headers = details.requestHeaders || [];
    const rotatedUA = USER_AGENTS[state.uaIndex % USER_AGENTS.length];
    for (const h of headers) {
      if (h.name.toLowerCase() === "user-agent" && state.uaIndex > 0) {
        h.value = rotatedUA;
      }
    }
    for (const custom of state.customHeaders) {
      if (!custom.name) continue;
      const idx = headers.findIndex((h) => h.name.toLowerCase() === custom.name.toLowerCase());
      if (idx >= 0) headers[idx].value = custom.value;
      else headers.push({ name: custom.name, value: custom.value });
    }

    if (details.type === "main_frame" || details.type === "xmlhttprequest") {
      state.requests.unshift({
        method: details.method,
        url: details.url,
        time: new Date().toISOString().slice(11, 19),
        headers: headers.slice(0, 20)
      });
      if (state.requests.length > 60) state.requests.pop();
    }

    return { requestHeaders: headers };
  },
  { urls: ["<all_urls>"] },
  ["blocking", "requestHeaders"]
);

browser.webRequest.onHeadersReceived.addListener(
  (details) => {
    if (details.type !== "main_frame") return;
    const hdrs = {};
    const cookieIssues = [];
    for (const h of details.responseHeaders || []) {
      const k = h.name.toLowerCase();
      hdrs[k] = h.value || "";
      if (k === "set-cookie") {
        const v = (h.value || "").toLowerCase();
        const flags = [];
        if (!v.includes("httponly")) flags.push("missing HttpOnly");
        if (!v.includes("secure")) flags.push("missing Secure");
        if (!v.includes("samesite")) flags.push("missing SameSite");
        if (flags.length) cookieIssues.push(flags.join(", "));
      }
    }

    const notes = [];
    if (!hdrs["content-security-policy"]) notes.push("Missing CSP");
    if (!hdrs["strict-transport-security"]) notes.push("Missing HSTS");
    if (!hdrs["x-frame-options"]) notes.push("Missing X-Frame-Options");
    if (hdrs["access-control-allow-origin"] === "*") notes.push("Wildcard CORS (*)");
    if (cookieIssues.length) notes.push(`Cookies: ${cookieIssues.length} weak flag(s)`);

    state.headerAudits.unshift({ url: details.url, issues: notes, time: new Date().toISOString().slice(11, 19) });
    if (state.headerAudits.length > 25) state.headerAudits.pop();
  },
  { urls: ["<all_urls>"] },
  ["responseHeaders"]
);

function resolveSearchUrl(input) {
  const trimmed = (input || "").trim();
  if (!trimmed) return null;
  if (trimmed.startsWith("@")) {
    const [bang, ...rest] = trimmed.split(/\s+/);
    const engine = enginesCatalog.engines.find((e) => e.bang.toLowerCase() === bang.toLowerCase());
    if (engine) {
      return engine.url.replace("{q}", encodeURIComponent(rest.join(" ")));
    }
  }
  const def = enginesCatalog.engines.find((e) => e.id === enginesCatalog.default_engine) || enginesCatalog.engines[0];
  return def ? def.url.replace("{q}", encodeURIComponent(trimmed)) : `https://duckduckgo.com/?q=${encodeURIComponent(trimmed)}`;
}

if (browser.omnibox) {
  browser.omnibox.onInputEntered.addListener((text) => {
    const targetUrl = resolveSearchUrl(text);
    if (targetUrl) browser.tabs.create({ url: targetUrl });
  });
}

function mergeUnique(arr, incoming, limit = 120) {
  const set = new Set(arr);
  for (const item of incoming || []) {
    if (set.size >= limit) break;
    set.add(item);
  }
  return Array.from(set);
}

async function handleScan(text, domNotes) {
  if (domNotes && domNotes.length) {
    state.findings.domNotes = mergeUnique(state.findings.domNotes, domNotes, 80);
  }
  const res = await sendNative({ cmd: "scan_content", text: (text || "").slice(0, 250000) });
  if (res && res.ok) {
    state.findings.endpoints = mergeUnique(state.findings.endpoints, res.endpoints);
    state.findings.urls = mergeUnique(state.findings.urls, res.urls);
    state.findings.jwts = mergeUnique(state.findings.jwts, res.jwts);
    state.findings.secrets = mergeUnique(state.findings.secrets, res.secrets);
  }
}

async function burnSession() {
  await browser.browsingData.remove(
    { since: 0 },
    { cache: true, cookies: true, history: true, localStorage: true, indexedDB: true, formData: true }
  ).catch(() => {});
  await sendNative({ cmd: "burn_profile_cache" });
  state.uaIndex = (state.uaIndex + 1) % USER_AGENTS.length;
  state.findings = { endpoints: [], urls: [], jwts: [], secrets: [], domNotes: [] };
  state.headerAudits = [];
  state.requests = [];
  savePrefs();
  return { ok: true, ua: USER_AGENTS[state.uaIndex] };
}

browser.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
  (async () => {
    switch (msg.type) {
      case "get_state":
        return sendResponse({ ok: true, state, enginesCatalog });
      case "set_proxy":
        state.proxyMode = msg.mode || "auto";
        if (msg.customProxy) state.customProxy = msg.customProxy;
        savePrefs();
        await refreshProxyHealth();
        return sendResponse({ ok: true, state });
      case "set_scope":
        state.scopeGuard = Boolean(msg.enabled);
        if (typeof msg.target === "string") {
          state.target = msg.target.trim();
          await sendNative({ cmd: "set_target", target: state.target });
        }
        savePrefs();
        return sendResponse({ ok: true, state });
      case "set_headers":
        state.customHeaders = Array.isArray(msg.headers) ? msg.headers : [];
        savePrefs();
        return sendResponse({ ok: true });
      case "set_dom_hook":
        state.domHookEnabled = Boolean(msg.enabled);
        savePrefs();
        return sendResponse({ ok: true });
      case "open_container": {
        const list = await browser.contextualIdentities.query({ name: msg.role });
        const cid = list && list[0] ? list[0].cookieStoreId : undefined;
        await browser.tabs.create({ cookieStoreId: cid, url: msg.url || "about:newtab" });
        return sendResponse({ ok: true });
      }
      case "page_scan":
        await handleScan(msg.text || "", msg.domNotes || []);
        return sendResponse({ ok: true });
      case "export_findings": {
        const all = [
          ...state.findings.endpoints,
          ...state.findings.urls,
          ...state.findings.secrets
        ];
        const res = await sendNative({ cmd: "log_findings", items: all });
        return sendResponse(res);
      }
      case "burn_session":
        return sendResponse(await burnSession());
      case "open_sidebar":
        if (browser.sidebarAction && browser.sidebarAction.open) {
          await browser.sidebarAction.open();
        }
        return sendResponse({ ok: true });
      case "fanout_search": {
        const urls = Array.isArray(msg.urls) ? msg.urls : [];
        for (const u of urls) {
          await browser.tabs.create({ url: u, active: false });
        }
        return sendResponse({ ok: true, count: urls.length });
      }
      default:
        return sendResponse({ ok: false });
    }
  })();
  return true;
});

init();
