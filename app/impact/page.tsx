import ImpactWorld from "@/components/ImpactWorld";
import UsefulProblems, { USEFUL_META } from "@/components/UsefulProblems";
import { IMPACT_WORLD_ENABLED } from "@/lib/flags";
import { getProblem } from "@/lib/catalog";
import { physicsProblem } from "@/lib/physics";
import { shown, type Published } from "@/lib/impactworld";
import PUBLISHED from "@/content/impact/published.json";
import { biologyProblem } from "@/lib/biology";
import { csProblem } from "@/lib/cs";
import { chemProblem } from "@/lib/chemistry";
import { neuroProblem } from "@/lib/neurology";
import { byArea, worldProblems, type Field, type World } from "@/lib/impactentries";
import WORLD from "@/content/impact/world.json";

// NEXT_PUBLIC_IMPACT_WORLD=1: "Our results in the world" (content/impact/world.json and published.json); off: the most useful problems, as before.
export const metadata = IMPACT_WORLD_ENABLED
  ? {
      title: "Our results in the world",
      description: "What changed because these problems were solved: results proved on Left to Solve and used in papers, libraries and databases, each with its source.",
    }
  : USEFUL_META;

/** A result of the mathematics catalogue (/p/<id>) or of physics (/physics/p/<id>). */
function find(id: string): { title: string; href: string } | null {
  const p = getProblem(id);
  if (p) return { title: p.title, href: `/p/${encodeURIComponent(id)}` };
  const ph = physicsProblem(id);
  return ph ? { title: ph.title, href: `/physics/p/${encodeURIComponent(id)}` } : null;
}

/** The problem's own page exists: an entry whose problem left its catalogue is not shown. */
const PAGE: Record<Field, (id: string) => unknown> = { Mathematics: getProblem, Physics: physicsProblem, Biology: biologyProblem, "Computer science": csProblem, Chemistry: chemProblem, Neurology: neuroProblem };
const exists = (e: { id: string; field: Field }) => !!PAGE[e.field]?.(e.id);
// A file that breaks a rule shows nothing (the test names the rule).
const world = () => { const w = WORLD as World; return worldProblems(w).length ? { ...w, solved: [], open: [] } : w; };

export default function ImpactPage() {
  return IMPACT_WORLD_ENABLED ? <ImpactWorld data={shown(PUBLISHED as Published, (id) => !!find(id))} find={find} solved={byArea(world().solved, exists)} open={byArea(world().open, exists)} /> : <UsefulProblems />;
}
