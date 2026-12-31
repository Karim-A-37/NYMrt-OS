/* NYMrt Red Team Suite — Passive Page Recon & Optional DOM Monitor */
"use strict";

(function () {
  if (!document || !document.documentElement) return;

  function collectDomNotes() {
    const notes = [];
    // Hidden inputs
    const hidden = document.querySelectorAll('input[type="hidden"]');
    if (hidden.length > 0) {
      const names = Array.from(hidden).slice(0, 12).map((el) => el.name || el.id || "unnamed");
      notes.push(`Hidden inputs (${hidden.length}): ${names.join(", ")}`);
    }

    // HTML comments
    const walker = document.createTreeWalker(document.documentElement, NodeFilter.SHOW_COMMENT);
    let commentCount = 0;
    while (walker.nextNode() && commentCount < 6) {
      const txt = (walker.currentNode.nodeValue || "").trim().replace(/\s+/g, " ");
      if (txt.length >= 6) {
        notes.push(`Comment: ${txt.slice(0, 80)}`);
        commentCount += 1;
      }
    }

    // Linked JS files
    const scripts = Array.from(document.querySelectorAll("script[src]")).map((s) => s.src);
    if (scripts.length > 0) {
      notes.push(`External scripts: ${scripts.length}`);
    }
    return { notes, scriptUrls: scripts.slice(0, 20) };
  }

  const dom = collectDomNotes();
  const sampleText = [
    location.href,
    ...dom.scriptUrls,
    (document.documentElement.innerHTML || "").slice(0, 180000)
  ].join("\n");

  browser.runtime.sendMessage({
    type: "page_scan",
    text: sampleText,
    domNotes: dom.notes
  }).catch(() => {});

  // Lightweight postMessage listener log
  window.addEventListener("message", (ev) => {
    const preview = typeof ev.data === "string" ? ev.data.slice(0, 60) : typeof ev.data;
    browser.runtime.sendMessage({
      type: "page_scan",
      text: "",
      domNotes: [`postMessage from ${ev.origin || "unknown"}: ${preview}`]
    }).catch(() => {});
  });
})();
