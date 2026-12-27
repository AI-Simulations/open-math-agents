// /track?q=@handle under the Worker's MY_SENDS (lib/mysends.ts, components/MySends.tsx): the words of each state of a file and of its
// points, no sentence for a state it does not know, the two reads on a real SQLite, the page's markup, and the languages.
// Run: node --experimental-strip-types --no-warnings --test tests/mysends.test.mjs   (Node 22.15+, module.registerHooks)
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { registerHooks } from "node:module";
import { DatabaseSync } from "node:sqlite";
import test from "node:test";
import ts from "typescript";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";

const ROOT = new URL("../", import.meta.url);
const T = globalThis.__mysends = { rows: [], open: [] };
const STUBS = {
  "@/lib/submitenv": "export const submitStore = () => globalThis.__mysends.rows && { recentSends: async () => globalThis.__mysends.rows };",
  "@/lib/submissions": `export const getPrList = async () => globalThis.__mysends.open && {}; export const submissionMeaning = (s) => "MEANING " + s.state;
    export const openStates = () => new Map(globalThis.__mysends.open.map((s) => [s.pr, s]));`,
};
registerHooks({
  resolve(s, ctx, next) {
    if (Object.hasOwn(STUBS, s)) return { url: new URL(`./stub.mjs?${encodeURIComponent(s)}`, import.meta.url).href, shortCircuit: true, format: "module" };
    if (!s.startsWith("@/")) return next(s, ctx);
    if (s.endsWith(".json")) return { ...next(new URL(s.slice(2), ROOT).href, ctx), importAttributes: { type: "json" } };
    const u = [".tsx", ".ts"].map((e) => new URL(s.slice(2) + e, ROOT)).find((x) => existsSync(x));
    assert.ok(u, s);
    return { url: u.href, shortCircuit: true };
  },
  load(url, ctx, next) {
    if (url.includes("/stub.mjs?")) return { format: "module", source: STUBS[decodeURIComponent(url.split("?")[1])], shortCircuit: true };
    if (!url.endsWith(".tsx")) return next(url, ctx);
    return { format: "module", shortCircuit: true, source: ts.transpile(readFileSync(new URL(url), "utf8"), { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX }) };
  },
});
const { creditLine, placeLine, PLACE_CAP, mySendsOn } = await import("../lib/mysends.ts");
const NOW = Date.parse("2026-12-27T10:00:00Z");

test("off unless the variable is exactly 1", () => {
  delete process.env.MY_SENDS; assert.equal(mySendsOn(), false);
  process.env.MY_SENDS = "true"; assert.equal(mySendsOn(), false);
  process.env.MY_SENDS = "1"; assert.equal(mySendsOn(), true);
});

test("the points of a merged file: one sentence for each state, a date only while it is ahead, none for anything else", () => {
  const say = (credit, due = null, state = "landed") => creditLine({ state, credit, due }, NOW);
  assert.match(say("ok").text, /points counted/);
  assert.match(say("owed").text, /being recorded/);
  assert.deepEqual([say("held", "2026-12-28T09:00:00Z").date, /wait until \{date\}/.test(say("held", "2026-12-28T09:00:00Z").text)], ["2026-12-28T09:00:00.000Z", true]);
  for (const due of ["2026-12-27T09:00:00Z", null, "?"]) assert.deepEqual([say("held", due).date, /wait is over/.test(say("held", due).text)], [undefined, true], String(due));
  assert.match(say("withheld").text, /reading it again/);
  assert.match(say("refused").text, /were refused; any compensation/);
  for (const credit of [null, "", "new-state"]) assert.equal(say(credit), null);
  for (const state of [null, "queued", "claimed", "accepted", "rejected", "quarantined"]) assert.equal(say("ok", null, state), null, String(state));
});

test("the place in the queue is about, capped, and absent when it was not read", () => {
  assert.deepEqual(placeLine(0), { text: "No file sent earlier is waiting." });
  assert.deepEqual(placeLine(12), { text: "About {n} files sent earlier are still waiting.", n: 12 });
  assert.equal(placeLine(PLACE_CAP).n, PLACE_CAP);
  assert.deepEqual(placeLine(PLACE_CAP + 1), { text: "More than {n} files sent earlier are still waiting.", n: PLACE_CAP });
  for (const x of [null, undefined, -1, NaN, 1.5]) assert.equal(placeLine(x), null);
});

test("the reads: the person's latest files whatever the case of the name, the count stopped at its cap, both by index", async () => {
  const { D1SubmitStore } = await import("../lib/submitstore.ts");
  const db = new DatabaseSync(":memory:");
  db.exec(`CREATE TABLE sub_submissions(id TEXT PRIMARY KEY, handle TEXT, received_at TEXT);
    CREATE INDEX sub_submissions_handle ON sub_submissions (handle COLLATE NOCASE, received_at);
    CREATE TABLE sub_receipts(seq INTEGER PRIMARY KEY, submission TEXT, path TEXT, received_at TEXT);
    CREATE INDEX sub_receipts_submission ON sub_receipts (submission);
    CREATE TABLE sub_queue(seq INTEGER PRIMARY KEY, state TEXT, reason TEXT, credit TEXT, credit_due TEXT);
    CREATE INDEX sub_queue_state ON sub_queue (state, seq);`);
  for (let n = 1; n <= 30; n++) {
    db.prepare("INSERT INTO sub_submissions VALUES (?, ?, ?)").run("s" + n, n % 3 ? "Bob" : "Alice", `2026-12-${String(n).padStart(2, "0")}`);
    db.prepare("INSERT INTO sub_receipts VALUES (?, ?, ?, '2026-12-27')").run(n, "s" + n, `proofs/p${n}.lean`);
    db.prepare("INSERT INTO sub_queue VALUES (?, ?, NULL, ?, ?)").run(n, n === 3 ? "landed" : "queued", n === 3 ? "held" : null, n === 3 ? "2026-12-28" : null);
  }
  const plans = [], bind = (sql) => (...a) => (plans.push(db.prepare("EXPLAIN QUERY PLAN " + sql).all(...a).map((x) => x.detail).join(" | ")), { all: async () => ({ results: db.prepare(sql).all(...a) }), first: async () => db.prepare(sql).get(...a) ?? null });
  const store = new D1SubmitStore({ prepare: (sql) => ({ bind: bind(sql) }) });
  store.init = async () => {};
  const mine = await store.recentSends("aLICE");
  assert.deepEqual(mine.map((r) => r.seq), [30, 27, 24, 21, 18, 15, 12, 9, 6, 3]);
  assert.deepEqual({ ...mine.at(-1) }, { seq: 3, path: "proofs/p3.lean", at: "2026-12-27", state: "landed", reason: null, credit: "held", due: "2026-12-28" });
  assert.deepEqual({ ...(await store.recentSend(3)) }, { seq: 3, state: "landed", credit: "held", due: "2026-12-28" });
  assert.equal(await store.recentSend(99), null);
  assert.deepEqual([await store.queuePlace(1, 5), await store.queuePlace(5, 5), await store.queuePlace(30, 5)], [0, 3, 6]);
  assert.ok(plans.every((p) => !/SCAN (sub_|r\b|q\b)/.test(p)), plans.join("\n"));
  db.close();
});

test("the page: what each file waits for, a refusal with its reason, a file taken back is never called refused, and an unread list says so", async () => {
  const MySends = (await import("../components/MySends.tsx")).default;
  const html = async () => renderToStaticMarkup(await MySends({ handle: "alice" }));
  const row = (seq, x) => ({ seq, path: `proofs/p${seq}.lean`, at: "2026-12-27", state: "queued", reason: null, credit: null, due: null, ...x });
  T.rows = [row(5), row(4, { state: "claimed" }), row(3, { state: "landed", credit: "withheld" }), row(2, { state: "rejected", reason: "does not <b>compile</b>" }), row(1, { state: "rejected", reason: "withdrawn by its author on 2026-12-01 10:00 UTC, before a decision" })];
  T.open = [{ pr: 7, id: "mo-1", state: "queued", at: "2026-12-26", url: "https://github.com/x/pull/7" }];
  const h = await html();
  assert.equal(h.match(/>queued/g)?.length, 2);
  assert.match(h, /data-credit="withheld"[^>]*>Merged\. The points wait/);
  assert.ok(h.includes("&lt;b&gt;compile") && !h.includes("<b>compile"));
  assert.match(h, /withdrawn by its author/); assert.equal(h.match(/rejected|refused/gi)?.length ?? 0, 1);
  assert.ok(h.includes('href="https://github.com/x/pull/7"') && h.includes("MEANING queued"));
  T.rows = null; T.open = null;
  const none = await html();
  assert.ok(none.includes("Site receipts unavailable") && none.includes("The list of pull requests is unavailable"));
});

test("every sentence is in every language, with its own values", () => {
  const files = ["lib/mysends.ts", "components/MySends.tsx"].map((f) => readFileSync(new URL(f, ROOT), "utf8")).join("\n");
  const said = [...files.matchAll(/(?:\bN|\btx)\("((?:[^"\\]|\\.)+)"/g)].map((m) => JSON.parse(`"${m[1]}"`));
  assert.ok(said.length >= 16);
  for (const code of ["fr", "es", "pt", "zh", "hi", "it"]) {
    const d = JSON.parse(readFileSync(new URL(`content/i18n/${code}.json`, ROOT), "utf8"));
    for (const s of said) {
      assert.ok(d[s], `${code}: ${s}`);
      assert.deepEqual((d[s].match(/\{\w+\}/g) ?? []).sort(), (s.match(/\{\w+\}/g) ?? []).sort(), `${code}: ${s}`);
    }
  }
});
