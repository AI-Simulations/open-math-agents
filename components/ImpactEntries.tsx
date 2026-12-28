import type { ReactNode } from "react";
import Link from "@/components/Link";
import type { OpenEntry, SolvedEntry } from "@/lib/impactentries";

const STRENGTH: Record<string, string> = { direct: "Usable as it is", "one step": "One step from use", background: "Basic knowledge" };
const host = (u: string) => new URL(u).hostname.replace(/^www\./, "");

function Entry({ e, tags, about, children }: { e: SolvedEntry | OpenEntry; tags: string[]; about: ReactNode; children: ReactNode }) {
  return (
    <section style={{ borderBottom: "1px solid var(--line)", padding: "14px 0" }}>
      <h4 style={{ fontSize: "1.05rem", margin: 0, overflowWrap: "anywhere" }}><Link href={e.href}>{e.title}</Link></h4>
      <p style={{ color: "var(--muted)", fontSize: ".85rem", margin: "2px 0 6px" }}>{[e.field, ...tags].join(" · ")}</p>
      {children}
      <p style={{ margin: "6px 0", color: "var(--muted)" }}><b>What it does not do:</b> {e.limit}</p>
      <details style={{ fontSize: ".85rem", color: "var(--muted)" }}>
        <summary style={{ padding: "10px 0", minHeight: 44 }}>Sources</summary>
        <p style={{ margin: "6px 0 0" }}>{about}</p>
        <ul style={{ margin: "6px 0 0", paddingLeft: "1.2em" }}>
          {e.sources.map((s) => <li key={s.url + s.quote} style={{ margin: "8px 0" }}><a href={s.url} target="_blank" rel="noreferrer">{host(s.url)}</a>: “{s.quote}”</li>)}
        </ul>
      </details>
    </section>
  );
}

const Line = ({ name, children }: { name: string; children: ReactNode }) => <p style={{ margin: "6px 0" }}><b>{name}:</b> {children}</p>;

/** The two lists of /impact ("Our results in the world"): solved here, and open problems worth solving first. English only. */
export function SolvedEntries({ groups }: { groups: { area: string; entries: SolvedEntry[] }[] }) {
  return groups.map((g) => (
    <div key={g.area}>
      <h3>{g.area}</h3>
      {g.entries.map((e) => (
        <Entry key={e.id} e={e} tags={[STRENGTH[e.strength]]} about={<>The answer is on <Link href={e.href}>the problem’s page</Link>. The texts below show the question and why it matters, not the answer.</>}>
          <Line name="Before">{e.before}</Line>
          <Line name="Now">{e.now}</Line>
          <Line name="Who can use it">{e.use}</Line>
        </Entry>
      ))}
    </div>
  ));
}

export function OpenEntries({ groups }: { groups: { area: string; entries: OpenEntry[] }[] }) {
  return groups.map((g) => (
    <div key={g.area}>
      <h3>{g.area}</h3>
      {g.entries.map((e) => (
        <Entry key={e.id} e={e} tags={[e.difficulty[0].toUpperCase() + e.difficulty.slice(1)]} about="Where the question and its use come from:">
          <Line name="Question">{e.question}</Line>
          <Line name="Why it matters">{e.why}</Line>
          <Line name="A first step that counts">{e.progress}</Line>
        </Entry>
      ))}
    </div>
  ));
}
