/**
 * What /track?q=@handle says of each thing a person sent (components/MySends.tsx; the Worker's MY_SENDS = "1"; without it
 * the page is as before): its state, what happened to its points, and why they wait, in plain words. Pure: the words are
 * chosen here from what the queue records (lib/submitstore.ts recentSends), never guessed: a state this file does not
 * know gets no sentence. Tested in tests/mysends.test.mjs.
 */
import { N } from "@/lib/i18n";

export const mySendsOn = () => process.env.MY_SENDS === "1";

export type Send = {
  seq: number; path: string; at: string; state: string | null; reason: string | null;
  credit: string | null; due: string | null;
};
export type Line = { text: string; date?: string };

/**
 * The sentence about the points of a merged file (sub_queue.credit, tools/site_batch.sh credit_one), or null when there is
 * nothing sure to say. held: the statement, or the reduction the step builds on, was less than 48 hours on main when the file was
 * merged; rarely, the flags could not be read and the date is that of the next try. The time being over, the next pass pays or says why not. withheld: the statement is flagged. No date is given once it is past.
 */
export function creditLine(s: Pick<Send, "state" | "credit" | "due">, now: number): Line | null {
  if (s.state !== "landed") return null; // (accepted: not on main yet)
  switch (s.credit) {
    case "ok": return { text: N("Merged, points counted.") };
    case "owed": return { text: N("Merged. The points are being recorded.") };
    case "held": {
      const t = Date.parse(s.due ?? "");
      return Number.isFinite(t) && t > now
        ? { text: N("Merged. The points wait until {date} at least: the problem, or the step it builds on, is recent, and we leave time to check its Lean statement."), date: new Date(t).toISOString() }
        : { text: N("Merged. The wait is over: the points are being recorded.") };
    }
    case "withheld": return { text: N("Merged. The points wait: this Lean statement has been flagged, and someone is reading it again.") };
    case "refused": return { text: N("Merged. The points for this file were refused; any compensation shows on your profile.") };
    default: return null;
  }
}

/** Above this, the place is "more than": the count stops there (lib/submitstore.ts queuePlace). */
export const PLACE_CAP = 5000;
/** The place of a waiting file: how many files sent before it still wait. Later files can be checked first, so it is "about". */
export function placeLine(before: number | null | undefined): { text: string; n?: number } | null {
  if (typeof before !== "number" || !Number.isSafeInteger(before) || before < 0) return null;
  if (before > PLACE_CAP) return { text: N("More than {n} files sent earlier are still waiting."), n: PLACE_CAP };
  return before === 0 ? { text: N("No file sent earlier is waiting.") } : { text: N("About {n} files sent earlier are still waiting."), n: before };
}
