// ==UserScript==
// @name         OpenCode local web defaults
// @namespace    https://github.com/arran4/dotfiles
// @version      1.0.1
// @description  Seed preferred settings on a fresh local OpenCode web profile (including auto-approval).
// @match        http://127.0.0.1/*
// @match        http://localhost/*
// @run-at       document-start
// @grant        none
// @noframes
// ==/UserScript==

(() => {
  "use strict";

  // Match patterns do not reliably constrain ports across userscript managers.
  if (location.protocol !== "http:" || location.port !== "4096" ||
      !["127.0.0.1", "localhost"].includes(location.hostname)) return;

  // Only the differences from the OpenCode v2.4.5 production web defaults.
  // Upstream Persistence.withInitial fills in the remaining factory defaults.
  const defaults = {
    general: {
      showTurnDiffs: true,
      followUpBehavior: "queue",
      tabGroups: true,
      sharedSidePanel: true,
    },
    appearance: { tabLayout: "vertical" },
    permissions: { autoApprove: true },
    notifications: { agent: true, errors: true },
  };

  try {
    // A default, not a policy: never overwrite an existing settings document.
    // Clearing site storage intentionally allows the defaults to be seeded again.
    // OpenCode 2.6 migrates the legacy settings key to the global namespace.
    // A profile with either key is already configured; do not seed over it.
    if (localStorage.getItem("settings.v3") === null &&
        localStorage.getItem("opencode.global.dat:settings.v3") === null) {
      localStorage.setItem("settings.v3", JSON.stringify(defaults));
    }
  } catch {
    // Storage may be unavailable; leave the application to its normal fallback.
  }
})();
