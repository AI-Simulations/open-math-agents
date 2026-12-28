// The two lists of "Our results in the world" (/impact while NEXT_PUBLIC_IMPACT_WORLD is "1"), from content/impact/world.json:
// solved here (what changed, for whom, what it does not do) and still open (which problems would help real life most).
// Only an entry with `read` (the ISO day someone other than its author checked it against its sources) is ever shown.
// No "@/" import, so the test reads this file as it is.

/** The parts of real life, in the order of the page. */
export const AREAS = ["Health", "Everyday life", "Environment", "Energy", "Transport", "Communication", "Computing", "Security", "Materials", "Quantum technology", "Physics and engineering", "Science"] as const;
/** The catalogues, and where their problem pages are. */
export const FIELD_PATH = { Mathematics: "/p/", Physics: "/physics/p/", Biology: "/biology/p/", "Computer science": "/cs/p/", Chemistry: "/chemistry/p/", Neurology: "/neurology/p/" } as const;
export type Field = keyof typeof FIELD_PATH;
export const STRENGTHS = ["direct", "one step", "background"] as const;
export const DIFFICULTIES = ["reachable", "hard", "very hard"] as const;

type Common = { id: string; field: Field; href: string; title: string; area: string; limit: string; strength: string; sources: { url: string; quote: string }[]; read: string | null };
export type SolvedEntry = Common & { before: string; now: string; use: string };
export type OpenEntry = Common & { question: string; why: string; progress: string; difficulty: string };
export type World = { about: string; updated: string; solved: SolvedEntry[]; open: OpenEntry[] };

const isDay = (s: unknown) => typeof s === "string" && /^\d{4}-\d{2}-\d{2}$/.test(s) && !Number.isNaN(Date.parse(`${s}T00:00:00Z`)) && new Date(`${s}T00:00:00Z`).toISOString().slice(0, 10) === s;
const EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/;
const text = (s: unknown, max: number) => typeof s === "string" && s.trim().length > 0 && s.length <= max && !EMAIL.test(s);
// Never ours to say: a claim of being first, or of helping a patient.
const CLAIMS = /\b(first[- ]ever|for the first time|first to (?:solve|prove)|world[- ]first|breakthrough|cures?|saves lives)\b/i;

function entryProblems(e: Common, words: Record<string, unknown>): string[] {
  const out: string[] = [];
  const base = Object.hasOwn(FIELD_PATH, e?.field ?? "") ? FIELD_PATH[e.field] : null;
  if (typeof e?.id !== "string" || !e.id) out.push("id: missing");
  if (!base) out.push("field: not a catalogue");
  else if (e.href !== base + encodeURIComponent(e.id)) out.push("href: not the problem's own page");
  if (!text(e?.title, 140)) out.push("title: at most 140 characters");
  if (!(AREAS as readonly string[]).includes(e?.area)) out.push(`area: one of ${AREAS.join(", ")}`);
  if (!(STRENGTHS as readonly string[]).includes(e?.strength)) out.push(`strength: one of ${STRENGTHS.join(", ")}`);
  for (const [k, v] of Object.entries({ ...words, limit: e?.limit })) {
    if (!text(v, 420)) out.push(`${k}: plain sentences, at most 420 characters`);
    else if (CLAIMS.test(v as string)) out.push(`${k}: a claim that is not ours to make`);
  }
  if (!Array.isArray(e?.sources) || !e.sources.length) out.push("sources: at least one");
  for (const s of Array.isArray(e?.sources) ? e.sources : []) if (typeof s?.url !== "string" || !/^https:\/\/[^\s"'<>]+$/.test(s.url) || !text(s?.quote, 500)) out.push("sources: an https address and the sentence it says");
  if (e?.read !== null && !isDay(e?.read)) out.push("read: the ISO day it was checked, or null for a draft");
  return out;
}

/** Every way the file breaks the rules, one line each; empty when it is fine. */
export function worldProblems(w: World): string[] {
  if (!w || typeof w !== "object" || !Array.isArray(w.solved) || !Array.isArray(w.open)) return ["file: solved and open are two lists"];
  const out = isDay(w.updated) ? [] : ["updated: not an ISO day"];
  const list = <T extends Common>(name: string, entries: T[], words: (e: T) => Record<string, unknown>) => {
    const seen = new Set<string>();
    for (const e of entries) {
      for (const p of entryProblems(e, words(e))) out.push(`${name} ${e?.id ?? "?"}: ${p}`);
      if (seen.has(e?.id)) out.push(`${name} ${e.id}: listed twice`);
      seen.add(e?.id);
    }
  };
  list("solved", w.solved, (e) => ({ before: e?.before, now: e?.now, use: e?.use }));
  list("open", w.open, (e) => ({ question: e?.question, why: e?.why, progress: e?.progress }));
  for (const e of w.open) if (!(DIFFICULTIES as readonly string[]).includes(e?.difficulty)) out.push(`open ${e?.id ?? "?"}: difficulty: one of ${DIFFICULTIES.join(", ")}`);
  return out;
}

/** What the page shows of a list: entries that were read and whose problem page exists, by area; strongest link to real life first. */
export function byArea<T extends Common>(entries: readonly T[], exists: (e: T) => boolean): { area: string; entries: T[] }[] {
  const ok = entries.filter((e) => isDay(e?.read) && exists(e));
  const rank = (e: T) => (STRENGTHS as readonly string[]).indexOf(e.strength);
  return AREAS.map((area) => ({ area: area as string, entries: ok.filter((e) => e.area === area).sort((a, b) => rank(a) - rank(b)) })).filter((g) => g.entries.length);
}
