// The two lists of /impact (lib/impactentries.ts, content/impact/world.json): the file's rules, and that an entry nobody read
// is never shown. Run: node --experimental-strip-types --no-warnings --test tests/impact-entries.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const { worldProblems, byArea, AREAS, FIELD_PATH } = await import("../lib/impactentries.ts");
const source = (p) => readFileSync(new URL(`../${p}`, import.meta.url), "utf8");
const WORLD = JSON.parse(source("content/impact/world.json"));

const base = (o = {}) => ({ id: "mo-1", field: "Mathematics", href: "/p/mo-1", title: "A title", area: "Health", limit: "It is a model.", strength: "direct", sources: [{ url: "https://arxiv.org/abs/1", quote: "A sentence." }], read: "2026-12-28", ...o });
const solved = (o = {}) => ({ ...base(), before: "Nobody knew.", now: "It is proved.", use: "Planners.", ...o });
const open = (o = {}) => ({ ...base(), question: "Is it so?", why: "Planners need it.", progress: "One case.", difficulty: "hard", ...o });
const world = (s = [], o = []) => ({ about: "x", updated: "2026-12-28", solved: s, open: o });

test("the file in the repository meets the rules", () => assert.deepEqual(worldProblems(WORLD), []));

test("an entry nobody read, or whose problem is gone, is not shown", () => {
  assert.deepEqual(byArea([solved({ read: null })], () => true), []);
  assert.deepEqual(byArea([solved({ read: "soon" })], () => true), []);
  assert.deepEqual(byArea([solved()], () => false), []);
  assert.equal(byArea([solved()], () => true)[0].entries.length, 1);
});

test("areas in the page's order, the most usable first", () => {
  const g = byArea([solved({ id: "a", area: "Energy" }), solved({ id: "b", strength: "background" }), solved({ id: "c" })], () => true);
  assert.deepEqual(g.map((x) => x.area), ["Health", "Energy"]);
  assert.deepEqual(g[0].entries.map((e) => e.id), ["c", "b"]);
  assert.equal(new Set(AREAS).size, AREAS.length);
});

test("each rule", () => {
  assert.deepEqual(worldProblems(world([solved()], [open()])), []);
  const bad = (o, re, make = solved) => assert.match(worldProblems(make === solved ? world([solved(o)]) : world([], [open(o)]))[0] ?? "", re);
  bad({ href: "/p/other" }, /own page/);
  bad({ field: "Biology" }, /own page/);
  bad({ field: "toString" }, /not a catalogue/);
  bad({ area: "Space" }, /area/);
  bad({ limit: "" }, /limit/);
  bad({ now: "Solved for the first time." }, /not ours to make/);
  bad({ use: "It cures people." }, /not ours to make/);
  bad({ sources: [] }, /at least one/);
  bad({ sources: [{ url: "http://x.org", quote: "x" }] }, /https/);
  bad({ read: "2026-02-31" }, /read/);
  bad({ difficulty: "easy" }, /difficulty/, open);
  assert.match(worldProblems(world([solved(), solved()]))[0], /listed twice/);
  assert.equal(worldProblems(null).length, 1);
});

test("a file that breaks a rule shows nothing, every catalogue has its lookup, English only", () => {
  const page = source("app/impact/page.tsx");
  assert.match(page, /worldProblems\(w\)\.length \? \{ \.\.\.w, solved: \[\], open: \[\] \} : w/);
  for (const f of Object.keys(FIELD_PATH)) assert.ok(page.includes(/^\w+$/.test(f) ? `${f}: ` : `"${f}": `), f);
  assert.doesNotMatch(source("components/ImpactEntries.tsx"), /\btx\(|\btr\(|lib\/i18n/);
});
