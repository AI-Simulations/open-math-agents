import Refused from "@/components/Refused";
import { fit, N, own, tx } from "@/lib/i18n";
import { creditLine, type Send } from "@/lib/mysends";
import { receiptState } from "@/lib/receiptwords";
import { whyOn } from "@/lib/refusal";
import { submitStore } from "@/lib/submitenv";
import { getPrList, openStates, submissionMeaning } from "@/lib/submissions";
import { utc } from "@/lib/track";
import { isWithdrawn } from "@/lib/withdrawcore";

const TAKEN_BACK = [N("withdrawn by its author on {date}, before a decision")];
const shown = (s: Send) => (s.state === "claimed" ? "queued" : s.state ?? "received");

/** One person's pull requests that are open, and their latest files sent through the site, each with what it waits for. */
export default async function MySends({ handle }: { handle: string }) {
  const now = Date.now();
  const [list, rows] = await Promise.all([getPrList().catch(() => null), submitStore()?.recentSends(handle).catch(() => undefined)]);
  const open = list ? [...openStates(list, handle.toLowerCase()).values()].sort((a, b) => b.at.localeCompare(a.at)) : null;
  return <div data-my-sends="" style={{ overflowWrap: "anywhere" }}>
    <h3 {...tx("Open pull requests")} />
    {!open ? <p {...tx("The list of pull requests is unavailable. Try again later.")} /> : !open.length ? <p {...tx("No open pull request.")} /> : <>
      <ol>{open.slice(0, 40).map((s) => <li key={s.pr}>
        <a href={s.url?.startsWith("https://github.com/") ? s.url : undefined}>#{s.pr}</a> · <span {...own()}>{s.id}</span>
        {s.state === "rejected" && whyOn() ? <Refused reason={s.reason} pr /> : <p {...own()}>{s.blocker ?? s.line ?? submissionMeaning(s)}</p>}
      </li>)}</ol>
      {open.length > 40 && <p {...tx("Only the latest {n} are shown.", { n: 40 })} />}
    </>}
    <h3 {...tx("Files sent through the site")} />
    {!rows ? <p {...tx("Site receipts unavailable. Try again later.")} /> : !rows.length ? <p {...tx("No recent receipts found.")} /> : <>
      <ol>{rows.map((s) => {
        const c = creditLine(s, now), gone = isWithdrawn(s.reason ?? undefined);
        return <li key={s.seq}>
          <a href={`/track?q=r/${s.seq}`} {...tx("Receipt {seq}", { seq: String(s.seq) })} /> · {s.path}
          <p>{gone ? <span {...fit(s.reason!, TAKEN_BACK)} /> : c ? <span data-credit={s.credit ?? ""} {...tx(c.text, c.date ? { date: utc(c.date) } : undefined)} /> : <span {...receiptState(shown(s))} />}</p>
          {!gone && s.state === "rejected" && (whyOn() ? <Refused reason={s.reason ?? undefined} /> : s.reason && <p {...own()}>{s.reason}</p>)}
        </li>;
      })}</ol>
      <p {...tx("The latest {n} submissions at most. Open a receipt to see its place in the queue.", { n: 20 })} />
    </>}
  </div>;
}
