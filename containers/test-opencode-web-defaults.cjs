const assert = require("node:assert/strict");
const { readFileSync } = require("node:fs");
const { join } = require("node:path");
const { runInNewContext } = require("node:vm");
const source = readFileSync(join(__dirname, "../home/dot_local/share/opencode/web-defaults.user.js"), "utf8");
const key = "settings.v3";
const expected = {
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
const run = (storage, url = "http://127.0.0.1:4096/") =>
  runInNewContext(source, {
    location: new URL(url),
    localStorage: {
      getItem: (k) => storage.get(k) ?? null,
      setItem: (k, v) => storage.set(k, v),
    },
  });

const fresh = new Map([["unrelated", "unchanged"]]);
run(fresh);
assert.deepEqual(JSON.parse(fresh.get(key)), expected);
assert.equal(fresh.size, 2);
assert.equal(fresh.get("unrelated"), "unchanged");

const custom = JSON.stringify({ appearance: { tabLayout: "horizontal" }, permissions: { autoApprove: false } });
fresh.set(key, custom);
run(fresh);
assert.equal(fresh.get(key), custom);
for (const existing of ["{}", "invalid", "null", ""]) {
  const storage = new Map([[key, existing]]);
  run(storage);
  assert.equal(storage.get(key), existing);
}
for (const existing of [custom, "{}", "invalid", "null", ""]) {
  const storage = new Map([["opencode.global.dat:settings.v3", existing]]);
  run(storage);
  assert.equal(storage.get("opencode.global.dat:settings.v3"), existing);
  assert.equal(storage.has(key), false);
}
const both = new Map([[key, custom], ["opencode.global.dat:settings.v3", "{}"]]);
run(both);
assert.equal(both.get(key), custom);
assert.equal(both.get("opencode.global.dat:settings.v3"), "{}");

const localhost = new Map();
run(localhost, "http://localhost:4096/");
assert.deepEqual(JSON.parse(localhost.get(key)), expected);
for (const url of ["http://localhost:4097/", "http://example.com:4096/", "https://localhost:4096/"]) {
  const storage = new Map();
  run(storage, url);
  assert.equal(storage.size, 0);
}
assert.doesNotThrow(() => runInNewContext(source, {
  location: new URL("http://localhost:4096/"),
  localStorage: { getItem() { throw Error("storage blocked"); } },
}));
console.log("OpenCode web defaults tests passed.");
