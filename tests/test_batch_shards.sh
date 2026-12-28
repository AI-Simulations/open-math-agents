#!/usr/bin/env bash
# batch-pr.yml's number of loop jobs (the repository variable BATCH_PR_SHARDS, 7 to 12; anything else 6), a loop job's set-up
# asked for again after a refusal, and a [batch]'s work tree on a time limit (tools/lane_rest.sh lane_checkout,
# LANE_CHECKOUT_LIMIT). The workflow's own expressions and blocks, tools/batch_pr.sh's own lines. No network.
# Run: bash tests/test_batch_shards.sh [shards|setup|checkout]
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); T=$(mktemp -d) || exit 1; trap 'rm -rf -- "$T"' EXIT
Y=$here/.github/workflows/batch-pr.yml; FAILS=0; fail() { echo "FAIL: $*" >&2; FAILS=$((FAILS + 1)); }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_CONFIG_NOSYSTEM=1 HOME=$T
part=${1:-all}; mkdir -p "$T/bin" "$T/s"
python3 -I - "$Y" "$T/s" <<'P' || { echo "FAIL: batch-pr.yml"; exit 1; }
import json, re, sys, yaml
text = open(sys.argv[1]).read(); w = yaml.safe_load(text); job = w["jobs"]["batch"]; steps = job["steps"]
name = {s.get("name"): s for s in steps}; ids = {s["id"]: s for s in steps if "id" in s}
# --- the matrix: read in one place, for every value and every kind of run
def ev(expr, **v):
    e = expr.strip().removeprefix("${{").removesuffix("}}")
    e = re.sub(r"\b(inputs|vars|steps|env)\.[\w.-]+", lambda m: repr(v.get(m[0], "")), e).replace("&&", " and ").replace("||", " or ")
    return eval(re.sub(r"!(?!=)", " not ", e).strip(), {"__builtins__": {}}, {"fromJSON": json.loads, "toJSON": json.dumps, "format": lambda f, *a: f.replace("{0}", str(a[0]))})
m = job["strategy"]["matrix"]["shard"]
six = list(range(6))
for n in range(7, 13): assert ev(m, **{"vars.BATCH_PR_SHARDS": str(n)}) == list(range(n)), n
for bad in ("", "6", "5", "0", "1", "13", "99", "-7", "7.0", " 7", "07", "eleven", "7,8", "true", "6 || 12"): assert ev(m, **{"vars.BATCH_PR_SHARDS": bad}) == six, bad
for n in ("", "11"):   # a site lane's run, a maintainer's: whatever the variable
    assert ev(m, **{"vars.BATCH_PR_SHARDS": n, "inputs.lane": "site-3"}) == ["site-3"]
    for k in ("inputs.pr", "inputs.dry_run", "inputs.credit_only", "inputs.site_release"): assert ev(m, **{"vars.BATCH_PR_SHARDS": n, k: "1"}) == [0], k
code = "\n".join(l for l in text.splitlines() if not l.lstrip().startswith("#"))
assert set(i for i, l in enumerate(code.splitlines()) if "vars.BATCH_PR_SHARDS" in l) == {next(i for i, l in enumerate(code.splitlines()) if l.lstrip().startswith("shard: ${{ fromJSON("))}, "the variable is read in one place"
work = next(s for s in steps if "BATCH_LOOP_MINUTES=" in s.get("run", ""))["run"]
assert "BATCH_SHARDS=${{ strategy.job-total }} BATCH_SHARD=${{ matrix.shard }}" in work and "BATCH_SHARDS=6" not in code
assert w["concurrency"]["group"] == "${{ inputs.lane && format('batch-pr-{0}', inputs.lane) || 'batch-pr' }}" and w["concurrency"]["cancel-in-progress"] is False   # (one loop run at a time)
# --- what is new is the loop's alone
loop = {"inputs.lane": "", "env.OMA_MIRROR_URL": "", "steps.co2.outcome": "failure"}
again = ids["co_again"]["if"]; assert ev(again, **loop) and not ev(again, **{**loop, "steps.co2.outcome": "skipped"}) and not ev(again, **{**loop, "env.OMA_MIRROR_URL": "x"})
flags = [s["env"]["LOOP_JOB"] for s in steps if "LOOP_JOB" in s.get("env", {})]; assert len(flags) == 3 and all(ev(f) == "1" for f in flags)
for k, x in (("inputs.lane", "site-0"), ("inputs.pr", "5"), ("inputs.dry_run", True), ("inputs.credit_only", True), ("inputs.site_release", "a")):
    assert not ev(again, **{**loop, k: x}) and all(ev(f, **{k: x}) == "" for f in flags), k
third = ids["co3"]["if"]; assert ev(third, **loop) and not ev(third, **{**loop, "steps.co_again.outputs.ok": "1"}) and name["Main could not be read, wait before try 3"]["if"] == third
order = [s.get("id") for s in steps]; assert order.index("co2") < order.index("co_again") < order.index("co3")
def out(f, s): open(f"{sys.argv[2]}/{f}", "w").write(s.replace("${{ github.repository }}", "o/r").replace("${{ github.run_id }}", "9"))
out("again", ids["co_again"]["run"]); out("fc", ids["fc"]["run"]); out("early", name["Stagger the checkout"]["run"]); out("late", name["Stagger the loop's start"]["run"])
out("clone", name["Main with history, for the checks and the batch commit"]["run"]); out("tree", name["Main's work tree, for the checks and the batch commit"]["run"])
out("retry", w["jobs"]["setup_retry"]["steps"][0]["run"])
r = work[work.index("for (( k = 6;"):]; out("outbox", r[:r.index("\n")])
out("work", r[:r.index("\n", r.index("bash tools/batch_pr.sh --loop"))])   # (from there to the loop's start)
P
cat > "$T/bin/sleep" <<'S'
#!/usr/bin/env bash
echo "${1%.*}" >> "$FX/slept"; echo $(( $(cat "$FX/ahead") + ${1%.*} )) > "$FX/ahead"
S
cat > "$T/bin/date" <<'S'
#!/usr/bin/env bash
if [[ $* == +%s ]]; then echo $(( $("$REAL_DATE" +%s) + $(cat "$FX/ahead") )); else exec "$REAL_DATE" "$@"; fi
S
REAL_DATE=$(command -v date); REAL_GIT=$(command -v git); export REAL_DATE REAL_GIT FX=$T; chmod +x "$T/bin/"*
clean() { : > "$T/slept"; echo 0 > "$T/ahead"; : > "$T/env"; : > "$T/out"; : > "$T/calls"; }
sum() { awk '{ s += $1 } END { print s + 0 }' "$T/slept"; }

if [[ $part == all || $part == shards ]]; then
# --- one shard for every open request, for every number of jobs: tools/batch_pr.sh's own lines
{ echo 'mine() {'; awk '/^    shards=\$\{BATCH_SHARDS:-1\}/ { on = 1 } /^    # \(the site.s sweep on its own clock/ { on = 0 } on' "$here/tools/batch_pr.sh"
  awk '/^    takes\(\) \{/ { on = 1 } on { print } on && /^    fi$/ { exit }' "$here/tools/batch_pr.sh"
  echo 'for n in $NUMBERS; do if takes "$n"; then echo "$n"; fi; done; }'; } > "$T/mine.sh"
grep -q 'shards=\${BATCH_SHARDS' "$T/mine.sh" && grep -q 'BATCH_SWEEP_ALONE' "$T/mine.sh" || fail "batch_pr.sh's lines not found"
source "$T/mine.sh"; NUMBERS="$(seq 389000 389999) 1 2 7 11 100000"
for alone in 0 1; do for total in 6 7 8 9 10 11 12; do
  for (( s = 0; s < total; s++ )); do ( BATCH_SHARDS=$total BATCH_SHARD=$s BATCH_SWEEP_ALONE=$alone mine 2>/dev/null ) > "$T/m.$s"; done
  cat "$T"/m.* | sort -n > "$T/all"; tr ' ' '\n' <<< "$NUMBERS" | sort -n > "$T/want"
  cmp -s "$T/all" "$T/want" || fail "$total jobs, sweep alone $alone: a request checked twice, or by none"
  (( ! alone )) || [[ ! -s $T/m.0 ]] || fail "$total jobs: shard 0 takes a batch"
  for (( s = alone; s < total; s++ )); do (( $(wc -l < "$T/m.$s") >= 1005 / total - 5 )) || fail "$total jobs: shard $s has $(wc -l < "$T/m.$s")"; done
  rm -f "$T"/m.*
done; done
# the variable changed while a run is going: its jobs keep the run's number (strategy.job-total, not the variable), so
# still one shard each; mixed numbers, which the workflow cannot make, would check some twice and others never
for s in 0 1 2 3 4 5; do ( BATCH_SHARDS=$(( s < 3 ? 6 : 11 )) BATCH_SHARD=$s BATCH_SWEEP_ALONE=1 mine 2>/dev/null ); done | sort -n > "$T/all"
! cmp -s "$T/all" "$T/want" || fail "the test cannot see a mixed run"
# --- the waits: apart from each other and from the lanes' slots, within the step's limit
for step in 0 1 60 100 119 120 999 x; do
  : > "$T/pairs"
  for s in 0 1 2 3 4 5 6 7 8 9 10 11; do
    clean; SHARD=$s GITHUB_ENV=$T/env PATH="$T/bin:$PATH" bash -e "$T/s/early"; a=$(sum); clean
    SHARD=$s STEP=$step LANE_COUNT=2 LOOP_START_DELAY=$a GITHUB_ENV=$T/env GITHUB_OUTPUT=$T/out PATH="$T/bin:$PATH" bash -e "$T/s/late" > /dev/null || fail "stagger $s"
    b=$(sum); (( b <= 660 )) || fail "step $step, shard $s waits $b s"; grep -qx "LOOP_START_DELAY=$(( a + b ))" "$T/env" || fail "shard $s's loop is not shorter by its waits"
    echo "$a $b" >> "$T/pairs"
    if (( s < 6 )); then e=60; [[ $step == x ]] || e=$(( step > 120 ? 120 : step )); (( a == s * 25 && b == s * e )) || fail "shard $s moved: $a $b"; else (( a > 300 )) || fail "shard $s in a lane's slot: $a"; fi
  done
  [[ $(cut -d' ' -f1 "$T/pairs" | sort -n | uniq -d) == "" ]] || fail "two shards read main at once"
  [[ $step == 0 || $step == 1 || $(cut -d' ' -f2 "$T/pairs" | sort -n | uniq -d) == "" ]] || fail "two shards start at once at step $step"
done
for i in 0 1 2 3 4 5 6; do clean; SHARD=site-$i GITHUB_ENV=$T/env PATH="$T/bin:$PATH" bash -e "$T/s/early"; (( $(sum) == (6 + i) * 25 )) || fail "site-$i's slot moved"; done
# --- the outboxes of shards 6 and up, and none more at six
for n in 6 11; do got=$(SITE_RECHECK_ARTIFACTS=x; eval "$(sed "s/\${{ strategy.job-total }}/$n/" "$T/s/outbox")"; echo "$SITE_RECHECK_ARTIFACTS")
  [[ $n == 6 && $got == x || $n == 11 && $got == "x oma-recheck-outbox-6 oma-recheck-outbox-7 oma-recheck-outbox-8 oma-recheck-outbox-9 oma-recheck-outbox-10" ]] || fail "outboxes at $n: $got"; done
# --- setup_retry: every job of the run, however many
cat > "$T/bin/gh" <<'S'
#!/usr/bin/env bash
if [[ $1 == workflow ]]; then echo run >> "$FX/calls"; elif [[ $* == */actions/runs/9/jobs* ]]; then cat "$FX/jobs"; fi
S
chmod +x "$T/bin/gh"
again() { clean; PATH="$T/bin:$PATH" bash -e "$T/s/retry" > "$T/log" 2>&1; [[ $(cat "$T/calls") == run ]]; }
jobs() { jq -n --argjson n "$1" '[range($n) | {name: "batch (\(.))", status: "completed", conclusion: "failure", steps: [{name: "Check and land the batch", status: "completed", conclusion: "skipped"}]}]
  + [{name: "setup_retry", status: "in_progress", steps: []}] | [{total_count: length, jobs: .[0:5]}, {total_count: length, jobs: .[5:]}]' > "$T/jobs"; }
for n in 6 7 11 12; do jobs $n; again || fail "setup retry with $n jobs: $(cat "$T/log")"; done
for n in 5 13; do jobs $n; ! again || fail "setup retry with $n jobs"; done
for f in 'del(.[1].jobs[-2])' 'del(.[1].jobs[2])' '.[1].jobs[4].steps[0].conclusion = "success"' '.[1].jobs[4].status = "in_progress"' '.[1].jobs[1].name = "batch (0)"'; do
  jobs 11; jq "$f" "$T/jobs" > "$T/j2"; mv "$T/j2" "$T/jobs"; ! again || fail "setup retry on $f"; done
fi

if [[ $part == all || $part == setup ]]; then
# git: its first BAD reads are refused, as git 2.54 and later says it with one try (ASK: Retry-After)
cat > "$T/bin/git" <<'S'
#!/usr/bin/env bash
case " $* " in *" fetch "*|*" clone "*)
  n=$(( $(cat "$FX/reads" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FX/reads"; echo "${GIT_HTTP_MAX_RETRIES:-unset}" >> "$FX/calls"
  if (( n <= ${BAD:-0} )); then
    [[ -z ${ASK:-} ]] && echo "error: RPC failed; HTTP 429 curl 22 The requested URL returned error: 429" >&2 || echo "fatal: unable to access 'https://github.com/o/r/': rate limited by 'https://github.com/o/r/', please try again in $ASK seconds" >&2
    exit 128
  fi
  ;;
esac
exec "$REAL_GIT" "$@"
S
chmod +x "$T/bin/git"; O=$T/seed; git init -q -b main "$O"; mkdir -p "$O/tools" "$O/data" "$O/.github" "$O/proofs"
echo x | tee "$O/tools/batch_lib.sh" > "$O/tools/batch_pr.sh"; echo '{"meta": {"upstreamCommit": "main"}}' > "$O/data/catalog.json"; echo y > "$O/.github/y"; echo z > "$O/proofs/z"
git -C "$O" add -A; git -C "$O" commit -qm c; git clone -q --bare "$O" "$T/o"; git -C "$T/o" config uploadpack.allowFilter true; git -C "$T/o" config uploadpack.allowAnySHA1InWant true
step() { local s=$1; shift; clean; rm -f "$T/reads"; RC=0; ( cd "$T/ws0" && env PATH="$T/bin:$PATH" RUNNER_TEMP="$T" GITHUB_WORKSPACE="$T/ws0" GITHUB_ENV="$T/env" GITHUB_OUTPUT="$T/out" "$@" bash -e "$T/s/$s" ) > "$T/log" 2>&1 || RC=$?; }
fresh() { rm -rf "$T/ws0"; mkdir -p "$T/ws0/.git/x"; echo part > "$T/ws0/.git/partial"; }
export URL="file://$T/o"
# (nothing here reaches the network: every GitHub address is the repository above)
git config --global "url.file://$T/o.insteadOf" https://github.com/o/r; git config --global --add "url.file://$T/o.insteadOf" https://github.com/google-deepmind/formal-conjectures
export GIT_ALLOW_PROTOCOL=file
# the loop's checkout, asked again: refused 3 times, then read; what a failed checkout left is gone
fresh; step again BAD=3
[[ $RC == 0 && $(cat "$T/out") == ok=1 && -s $T/ws0/tools/batch_pr.sh && -s $T/ws0/.github/y && ! -e $T/ws0/proofs && ! -e $T/ws0/.git/partial ]] || fail "asked again: $(cat "$T/log")"
[[ $(git -C "$T/ws0" symbolic-ref HEAD) == refs/heads/main ]] || fail "not on main"
mapfile -t p < "$T/slept"; (( ${#p[@]} == 4 && p[0] >= 60 && p[0] <= 90 && p[1] >= 120 && p[1] <= 180 && p[2] >= 240 && p[2] <= 360 && p[3] >= 240 )) || fail "pauses: ${p[*]}"
d=$(sed -n 's/^LOOP_START_DELAY=//p' "$T/env"); (( d >= $(sum) && d <= $(sum) + 30 )) || fail "the loop is not shorter by it: $d"
fresh; step again BAD=1 ASK=500; mapfile -t p < "$T/slept"; (( ${#p[@]} == 2 && p[1] >= 500 && p[1] < 530 )) || fail "Retry-After: ${p[*]}"
fresh; step again BAD=99; [[ $RC == 0 && ! -s $T/out && -e $T/ws0/.git/partial ]] && (( $(sum) <= 2400 && $(cat "$T/reads") <= 8 )) || fail "no end to it: $(sum) s"
fresh; step again BAD=99 ASK=3000; (( $(cat "$T/reads") == 1 && $(sum) <= 90 )) || fail "a wait longer than its time was made or cut"
# formal-conjectures, main's clone: the loop's job asks again; a site lane's as before
mkdir -p "$T/ws0"; rm -rf "$T/ws0"; mkdir -p "$T/ws0/tools" "$T/ws0/data"; cp "$here/tools/"*.sh "$T/ws0/tools/"; cp "$O/data/catalog.json" "$T/ws0/data/"
rm -rf "$T/fc"; step fc BAD=3 LOOP_JOB=1 OMA_FC="$T/fc"; [[ $RC == 0 && -s $T/fc/tools/batch_pr.sh ]] && (( $(wc -l < "$T/slept") == 3 )) || fail "formal-conjectures: $(cat "$T/log")"
rm -rf "$T/fc"; step fc BAD=99 LOOP_JOB=1 OMA_FC="$T/fc"; (( RC != 0 && $(sum) <= 1200 )) || fail "formal-conjectures: no end"
rm -rf "$T/fc"; step fc BAD=1 LOOP_JOB= OMA_FC="$T/fc"; (( RC != 0 )) && [[ $(cat "$T/reads") == 1 && $(cat "$T/calls") == unset && ! -s $T/slept ]] || fail "a site lane's formal-conjectures changed"
cl() { rm -rf "$T/main"; "$REAL_DATE" +%s > "$T/job-start"; step clone REUSED= STEP=0 WS="$T/main" "$@"; }
cl BAD=6 ASK=400 LOOP_JOB=1 SHARD=2 LOOP_START_DELAY=170; [[ $RC == 0 ]] && (( $(cat "$T/reads") == 7 )) || fail "the loop's clone: $(cat "$T/log")"
[[ ! -s $T/env ]] || fail "a late clone counted before the loop starts: $(cat "$T/env")"   # (counted once, just before the loop: below)
cl BAD=1 LOOP_JOB=1 SHARD=2; [[ $RC == 0 && ! -s $T/env ]] || fail "a clone in time shortens the loop"
cl BAD=1 ASK=700 LOOP_JOB=1 SHARD=2; (( RC == 0 && $(sum) >= 700 )) || fail "the clone's Retry-After"
cl BAD=99 LOOP_JOB=1 SHARD=2; (( RC == 1 && $(sum) <= 4500 && $(cat "$T/reads") <= 8 )) || fail "the loop's clone: no end ($(sum) s)"
cl BAD=99 LOOP_JOB= SHARD=site-7; (( RC == 1 && $(cat "$T/reads") == 4 && $(sum) <= 2580 )) && grep -q 'try 4 of 4' "$T/log" && [[ ! -s $T/env ]] || fail "a site lane's clone changed: $(cat "$T/log")"
# the work tree: the loop's up to 8 tries, a lane's four
cat > "$T/ws0/tools/lane_rest.sh" <<'S'
lane_tree() { local n=$(( $(cat "$FX/reads" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FX/reads"; (( n > ${BAD:-0} )) && return 0; [[ -z ${LANE_GIT_ERR:-} ]] || echo "please try again in 400 seconds" > "$LANE_GIT_ERR"; return 1; }
S
git init -q "$T/wt"
step tree WS="$T/wt" LOOP_JOB=1 BAD=2; (( RC == 0 && $(sum) >= 800 )) || fail "the loop's work tree: $(cat "$T/log")"
step tree WS="$T/wt" LOOP_JOB=1 BAD=99; (( RC == 1 && $(sum) <= 1980 )) || fail "the loop's work tree: no end"
step tree WS="$T/wt" LOOP_JOB= BAD=99; (( RC == 1 && $(cat "$T/reads") == 4 && $(sum) >= 420 && $(sum) < 510 )) || fail "a site lane's work tree changed"
rm -f "$T/bin/git"
fi

if [[ $part == all || $part == setup ]]; then
# --- the loop's time and its share of the map's REST calls, as the work step gives them to tools/batch_pr.sh. work <jobs>
# <seconds since the job's start, none: not known> <variables>...
mkdir -p "$T/wk/tools"; echo 'echo "$BATCH_LOOP_MINUTES $BATCH_MAP_REST_HOUR $BATCH_SHARDS" > "$FX/gave"' > "$T/wk/tools/batch_pr.sh"
work() { local n=$1 ago=$2; shift 2; rm -f "$T/gave" "$T/job-start"; [[ $ago == none ]] || echo $(( $("$REAL_DATE" +%s) - ago )) > "$T/job-start"
  sed "s/\${{ strategy.job-total }}/$n/g; s/\${{ matrix.shard }}/1/g; s/\${{ vars[^}]*}}/900/g" "$T/s/work" > "$T/work.sh"
  ( cd "$T/wk" && env RUNNER_TEMP="$T" BATCH_MAP_REST_HOUR=600 "$@" bash -e "$T/work.sh" ) > "$T/log" 2>&1 || fail "the work step: $(cat "$T/log")"
  read -r MIN HOUR SH < "$T/gave"; }
# (every set-up off the loop, once, whichever step took it: the loop's end and its last checks' 70 minutes within 270)
for ago in 0 300 1500 4200 7800 11000; do for d in "" 170 1600; do
  work 6 "$ago" LOOP_START_DELAY="$d"; up=$(( ${d:-0} > ago ? ${d:-0} : ago ))
  (( MIN * 60 <= 12000 - up && MIN * 60 > 12000 - up - 125 )) || fail "set-up of $ago s (staggers ${d:-0}): a loop of $MIN minutes"
done; done
work 6 13800; (( MIN <= 0 && 13800 + (MIN + 70) * 60 <= 16200 )) || fail "a set-up of 230 minutes: a loop of $MIN minutes"
work 6 none LOOP_START_DELAY=170; (( MIN == 197 )) || fail "the job's start not known: a loop of $MIN minutes, not less its staggers"
# (the map's calls: one job's as before at six, never more than six jobs' in all)
for n in 6 7 8 9 10 11 12; do for h in 600 30 5000; do
  work $n 0 BATCH_MAP_REST_HOUR=$h; [[ $SH == "$n" ]] && (( HOUR * n <= h * 6 && (HOUR + 1) * n > h * 6 && ( n > 6 || HOUR == h ) )) || fail "$n jobs, $h calls an hour each at six: $HOUR"
done; done
work 12 0 BATCH_MAP_REST_HOUR=x; [[ $HOUR == 45 ]] || fail "12 jobs, no number: $HOUR"
work 6 0 BATCH_MAP_REST_HOUR=x; [[ $HOUR == x ]] || fail "6 jobs, no number: $HOUR"
fi

if [[ $part == all || $part == checkout ]]; then
# --- a batch's work tree when GitHub refuses the one read of main's files: a real partial clone. The checkout without a read
# is made to stall (HANG) as it did on 28 Dec
O=$T/co-seed; git init -q -b main "$O"; mkdir -p "$O/tools" "$O/proofs"; for i in $(seq 30); do echo "$i" > "$O/tools/$i"; done; git -C "$O" add -A; git -C "$O" commit -qm a
git clone -q --bare "$O" "$T/co"; git -C "$T/co" config uploadpack.allowFilter true; git -C "$T/co" config uploadpack.allowAnySHA1InWant true
git clone -q --no-checkout --filter=blob:none "file://$T/co" "$T/co-ws"; git -C "$T/co-ws" sparse-checkout set tools; git -C "$T/co-ws" checkout -q main; A=$(git -C "$T/co-ws" rev-parse HEAD)
for i in $(seq 30); do echo "new $i" > "$O/tools/$i"; done; git -C "$O" add -A; git -C "$O" commit -qm b; M=$(git -C "$O" rev-parse HEAD); git -C "$O" push -q "$T/co" main
git -C "$T/co-ws" fetch -q origin +refs/heads/main:refs/batch/main; cp -r "$T/co-ws" "$T/co-ws0"
cat > "$T/bin/git" <<'S'
#!/usr/bin/env bash
case " $* " in
  *" fetch "*) n=$(( $(cat "$FX/reads" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$FX/reads"
    if (( n <= ${BAD:-0} )); then cat > /dev/null; [[ -z ${CUT:-} ]] || { echo "fatal: early EOF" >&2; exit 128; }
      echo "fatal: unable to access 'x': rate limited by 'x', please try again in ${ASK:-1} seconds" >&2; exit 128; fi ;;
  *" checkout "*) echo "checkout ${GIT_NO_LAZY_FETCH:-0}" >> "$FX/calls"
    if [[ ${GIT_NO_LAZY_FETCH:-0} == 1 && ${HANG:-0} == 1 ]]; then exec "$REAL_SLEEP" 60; fi
    if [[ ${GIT_NO_LAZY_FETCH:-0} == 1 && ${HANG:-0} == 2 ]]; then exit 1; fi
    if [[ ${GIT_NO_LAZY_FETCH:-0} != 1 && ${NOGIT:-0} == 1 ]]; then echo "error: 429" >&2; exit 1; fi ;;
esac
exec "$REAL_GIT" "$@"
S
printf '#!/usr/bin/env bash\nexit 1\n' > "$T/bin/gh"; REAL_SLEEP=$(command -v sleep); export REAL_SLEEP; chmod +x "$T/bin/"*
go() {  # variables...: lane_checkout of the new main; RC, TOOK (s, with the pauses made as if slept)
  rm -rf "$T/co-ws"; cp -r "$T/co-ws0" "$T/co-ws"; clean; rm -f "$T/reads"; local t0=$SECONDS; RC=0
  env PATH="$T/bin:$PATH" WS="$T/co-ws" ROOT="$here" REPO=o/r GH_TOKEN=x "$@" bash -c 'source "$ROOT/tools/batch_lib.sh"; source "$ROOT/tools/lane_rest.sh"; lane_checkout "$0" "$0"' "$M" > "$T/log" 2>&1 || RC=$?
  TOOK=$(( SECONDS - t0 + $(cat "$T/ahead") )); }
there() { [[ $RC == 0 && $(cat "$T/co-ws/tools/7") == "new 7" && $(git -C "$T/co-ws" rev-parse HEAD) == "$M" ]] && git -C "$T/co-ws" diff --quiet HEAD; }
go LANE_CHECKOUT_LIMIT=900; there && [[ $(cat "$T/calls") == "checkout 1" ]] || fail "nothing refused: $(cat "$T/log")"
go LANE_CHECKOUT_LIMIT=900 BAD=2 HANG=0; there && (( $(wc -l < "$T/slept") == 2 && TOOK < 400 )) || fail "refused twice: $RC, $(cat "$T/log")"
# refused to the end: over within the limit, the checkout over missing files never made (it would stall here for 60 s)
go LANE_CHECKOUT_LIMIT=900 BAD=999 HANG=1 NOGIT=1; (( RC != 0 && TOOK <= 900 )) && [[ $(cat "$T/calls") == "checkout 0" ]] || fail "refused to the end: $RC in $TOOK s, $(cat "$T/calls")"
[[ $(git -C "$T/co-ws" rev-parse HEAD) == "$A" && ! -e $T/co-ws/.git/index.lock ]] || fail "a checkout not made left something"
go LANE_CHECKOUT_LIMIT=900 BAD=999 ASK=700 NOGIT=1; (( RC != 0 && $(cat "$T/reads") == 1 && TOOK < 60 )) || fail "a wait past the limit was made: $TOOK s"
[[ -s $T/co-ws/.git/oma-lane/git-refused ]] || fail "the refusal is not noted for the next reads"
go LANE_CHECKOUT_LIMIT=900 BAD=1 CUT=1; there && [[ ! -s $T/slept && $(cat "$T/calls") == "checkout 0" ]] || fail "a read cut, not refused: waited, or not read by the checkout: $(cat "$T/log")"
# every file here and the checkout stalls all the same: cut, then the one that may read
go LANE_CHECKOUT_LIMIT=900 LANE_GIT_SECONDS=2 HANG=1; there && [[ $(paste -sd, "$T/calls") == "checkout 1,checkout 0" ]] || fail "a stalled checkout not cut: $(cat "$T/log")"
# no limit (unset, 0, no number): the commands as before
for l in "" 0 x -5; do go LANE_CHECKOUT_LIMIT="$l" BAD=1; there && [[ $(paste -sd, "$T/calls") == "checkout 1,checkout 0" && ! -s $T/slept ]] || fail "no limit ('$l') changed: $(cat "$T/calls") $(cat "$T/log")"; done
# --- a checkout cut while it writes: main plus a batch's reductions a, b and c, the time over at b (its filter waits). What
# was written is gone at once, and the next batch's checkout of main has main's files alone. Ended by TERM, and by KILL,
# which leaves git's lock; with the limit, and without it
mkdir -p "$O/reductions"; echo main > "$O/reductions/m.lean"; git -C "$O" add -A; git -C "$O" commit -qm d; M=$(git -C "$O" rev-parse HEAD)
for f in a b c; do echo "$f" > "$O/reductions/$f.lean"; done; git -C "$O" add -A; git -C "$O" commit -qm batch; B=$(git -C "$O" rev-parse HEAD); git -C "$O" push -q "$T/co" main
W=$T/co-ws1; git clone -q --no-checkout "file://$T/co" "$W"; git -C "$W" sparse-checkout set tools reductions; git -C "$W" checkout -q -f --detach "$M"; git -C "$W" update-ref refs/batch/main "$M"
echo 'reductions/b.lean filter=slow' > "$W/.git/info/attributes"; git -C "$W" config filter.slow.smudge "touch $T/atb; $REAL_SLEEP 20; cat"
cat > "$T/bin/timeout" <<'S'
#!/usr/bin/env bash
[[ $1 == -k && " $* " == *" checkout "* ]] || exec "$REAL_TIMEOUT" "$@"
shift 3; if [[ $SIG == KILL ]]; then exec "$REAL_TIMEOUT" --foreground -s KILL 2 "$@"; fi; exec "$REAL_TIMEOUT" -k 1 2 "$@"
S
REAL_TIMEOUT=$(command -v timeout); export REAL_TIMEOUT; chmod +x "$T/bin/timeout"
co1() { clean; RC=0; env PATH="$T/bin:$PATH" WS="$W" ROOT="$here" REPO=o/r GH_TOKEN=x "${@:2}" bash -c 'source "$ROOT/tools/batch_lib.sh"; source "$ROOT/tools/lane_rest.sh"; lane_checkout "$0" "$0"' "$1" > "$T/log" 2>&1 || RC=$?; }
has() { ( cd "$W/reductions" && echo * ); }
for sig in TERM KILL; do for l in 900 0; do
  rm -f "$T/atb"; co1 "$B" LANE_CHECKOUT_LIMIT=$l SIG=$sig HANG=$(( l ? 0 : 2 ))   # (HANG=2: without the limit, the first try, which has no time of its own, fails)
  [[ -e $T/atb && $RC != 0 && $(has) == m.lean ]] || fail "cut ($sig, limit $l): exit $RC, reductions: $(has), $(cat "$T/log")"
  co1 "$M" LANE_CHECKOUT_LIMIT=$l SIG=$sig
  [[ $RC == 0 && $(has) == m.lean && $(git -C "$W" rev-parse HEAD) == "$M" ]] || fail "after a cut ($sig, limit $l): exit $RC, reductions: $(has), $(cat "$T/log")"
done; done
# (one left by anything else goes too; one that cannot be taken away: no checkout, so no check on it; the batch's own stay)
echo x > "$W/reductions/x.lean"; co1 "$M" LANE_CHECKOUT_LIMIT=900; [[ $RC == 0 && $(has) == m.lean ]] || fail "a file left there stays: $(has)"
"$REAL_GIT" init -q "$W/reductions/r"; co1 "$M" LANE_CHECKOUT_LIMIT=900; [[ $RC != 0 ]] || fail "a work tree with files of no commit was given"; rm -rf "$W/reductions/r"
rm "$W/.git/info/attributes" "$T/bin/timeout"; co1 "$B" LANE_CHECKOUT_LIMIT=900; [[ $RC == 0 && $(has) == "a.lean b.lean c.lean m.lean" ]] || fail "the batch's own files: $(has)"
grep -q 'LANE_CHECKOUT_LIMIT=${BATCH_CHECKOUT_SECONDS:-0} lane_checkout ' "$here/tools/batch_pr.sh" || fail "batch_pr.sh gives no limit"
grep -q "BATCH_CHECKOUT_SECONDS=\"\${{ vars.BATCH_CHECKOUT_SECONDS || '900' }}\" .*BATCH\|BATCH_CHECKOUT_SECONDS=\"\${{ vars.BATCH_CHECKOUT_SECONDS || '900' }}\" SITE" "$Y" || fail "the loop gives no limit"
fi
(( FAILS == 0 )) || exit 1
echo "ok: the loop's number of jobs, its set-up asked again, a batch's work tree on a limit ($part)"
