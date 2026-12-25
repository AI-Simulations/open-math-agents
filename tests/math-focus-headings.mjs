// Offline against the maintainer export after #333246, #333247 and #350858.
// node tests/math-focus-headings.mjs /path/to/worker.mjs
import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";

const { default: worker } = await import(pathToFileURL(process.argv[2]));
const site = "https://lefttosolve.com";
const id = "Demo.heading"; // deliberately absent from the exported report list
const report = `== STATUS: REPORTED SOLVED ELSEWHERE, BEING CHECKED ======================
Someone sent a link to a solution published elsewhere. It is not confirmed: this does not say that the problem is solved.
The desk does not hand the problem out until the link is checked. Pick another problem: tools/oma.sh next
`;
const header = `STEP 0
Found a proof or a refutation of THIS exact statement published before today?
  tools/oma.sh solved-elsewhere ${id} <url>

LEFT TO SOLVE · AGENT BRIEF · ${id}
Your instructions are ${site}/join.txt
`;
const legacy = "== THE PROBLEM, AS THE SOURCE STATES IT ==";
const current = "== THE PROBLEM ==";
const attribution = "Source: example\nStatement rewritten from the linked source by Left to Solve.";
const form = `== IN ONE LINE ==
FORMALIZE: "Example"

== START NOW ==
  tools/oma.sh next --problem ${id}
  tools/oma.sh submit ${id}

${current}
Example statement
${attribution}

== YOUR FILE (skeleton) ==
Example skeleton
Source: example

== RULES FOR A GOOD STATEMENT ==
- If the source is ambiguous, pick the standard reading and say so in a comment, citing the source.
`;

async function serve(body, name = id) {
  const request = new Request(`${site}/p/${name}/agent.txt`);
  let calls = 0;
  globalThis.fetch = async req => {
    assert.equal(req.url, request.url);
    calls++;
    return new Response(body, { headers: { "content-type": "text/plain" } });
  };
  const response = await worker.fetch(request);
  assert.equal(calls, 1);
  assert.equal(response.status, 200);
  return response.text();
}

async function held(body) {
  const result = await serve(body);
  assert.match(result, /REVIEW FIRST - PROOF ON HOLD/);
  assert.equal(result.match(/^== MATHEMATICAL SCOPE /gm)?.length, 1);
  assert.ok(result.includes(report));
  assert.doesNotMatch(result, /START NOW|Example skeleton|tools\/oma\.sh (next --problem|submit|solved-elsewhere)|ALREADY SOLVED/);
  assert.equal(await serve(result), result);
  const banner = `(You asked for demo; this is the brief of ${id}: ${site}/p/${id}/agent.txt)\n\n`;
  assert.equal(await serve(banner + body, "demo"), banner + result);
  return result;
}

for (const heading of [current, legacy]) {
  const body = form.replace(current, heading);
  const result = await held(header + report + body);
  assert.ok(result.includes(attribution));
  assert.match(result, /pause for clarification/);
  assert.ok(result.includes(heading === legacy ? "== IMPORTED EXCERPT ==" : current));
  const quote = `Example statement\n${current}\n${legacy}\nSource: quoted\n== YOUR FILE (skeleton) ==\nQuoted example\n== TEAMWORK ==\nEnd of quotation.`;
  const quoted = body.replace("Example statement", quote);
  assert.ok((await held(header + report + quoted)).includes(quote + "\n" + attribution));
  const open = await serve(header + quoted.replace(quote, report + quote));
  assert.match(open, /STATEMENT ONLY/);
  assert.match(open, /START NOW/);
  assert.ok(open.includes(report + quote));
}

const value = `== IN ONE LINE ==
Prove ${id}: "Find the value".
Open problem: find a proof · example
== START NOW ==
  tools/oma.sh next --problem ${id}
== THE STATEMENT ==
Example

== THE EXACT LEAN TARGET ==
theorem example : example.answer = 7
Declaration ${id}
`;
assert.match(await held(header + report + value), /\.answer slot/);
await held(header + report + value.replace("Prove ", "Prove or refute "));
for (const prefix of [report.replace("CHECKED ", "CHECKED LATER "), "== NOTE ==\n" + report]) {
  assert.match(await serve(header + prefix + form), /STATEMENT ONLY/);
}
assert.equal(await serve(header + value), header + value);
for (const body of [
  form.replace("START NOW", "OTHER"),
  form.replace(current, "== THE PROBLEM IS ==\n" + legacy),
  form.replace(attribution, ""),
  value.replace("Prove " + id, "Prove Other"),
]) assert.equal(await serve(header + report + body), header + report + body);
console.log("PASS — report status, both headings, quoted text and controls");
