# Neurology candidates (nothing published)

28 candidates. None reviewed by a person. Every quote was matched against the text of its source, except where marked.

## Spiking neurons (random models)

### 1. Does a neuron that excites and then inhibits itself at the exact balance point always calm down again?

`hawkes-inhibition-critical-recurrence` - difficulty: hard

Fix $\lambda>0$. Let $X_0,X_1\in\mathbb N$ and, given the past, let $X_n$ (for $n\ge 2$) be Poisson with parameter $\max(0,\,2X_{n-1}-X_{n-2}+\lambda)$ (Poisson with parameter 0 is the constant 0). Is it true that for every $\lambda>0$ the Markov chain $(X_n,X_{n-1})$ on $\mathbb N^2$, started from $(0,0)$, returns to $(0,0)$ infinitely often with probability 1?

- Source: https://arxiv.org/abs/2305.08498, https://arxiv.org/abs/2409.01660
- Quote: "the case a = 2 presents large excursions away from 0 but deciphering transient or recurrent behavior is difficult"
- Known: For X_n ~ Poisson((a X_{n-1} + b X_{n-2} + lambda)_+) the first paper classifies almost all (a,b); the point (2,-1) lies on the boundary and is left open.
- Later search: Hawkes process inhibition memory two discrete-time critical case recurrence transience a=2 b=-1 Poisson autoregression positive part 2025 2026. No later answer found; the 2024 follow-up (second source) does not treat this point.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. If the answer depends on lambda, a proof of the negation (transience for one lambda) counts.
- Lean: Yes: a countable Markov chain with explicit Poisson transition probabilities; Mathlib has the Poisson law and Markov kernels.
- Real-world use: Hawkes processes are fitted to recorded spike trains; the source is motivated by inhibition between neurons. No direct use of this boundary case found.
- My tests: By hand: the state (0,0) can be reached from everywhere; formal scaling gives X ~ t^3, so lambda should be lower order. No simulation run.

### 2. Does enough delayed inhibition keep a self-exciting neuron stable, however strong the excitation?

`hawkes-three-step-memory-ergodic` - difficulty: hard

Let $a\in\mathbb R$, $0\le b<1$, $c<0$ and $\lambda>0$, and suppose $X^3-aX^2-bX-c$ has a negative discriminant. Let $X_n$, given the past, be Poisson with parameter $\max(0,\,aX_{n-1}+bX_{n-2}+cX_{n-3}+\lambda)$. Is the Markov chain $(X_n,X_{n-1},X_{n-2})$ on $\mathbb N^3$ always positive recurrent, meaning that the expected return time to $(0,0,0)$ from $(0,0,0)$ is finite?

- Source: https://arxiv.org/abs/2409.01660
- Quote: "If b ≤ 1 and c < 0 are such that Disc(P ) < 0, then (Xn ) is an ergodic Markov chain"
- Known: Proved for b < 0 and c < 0 (Theorem 2.2). For b > 1 with ab + c < 0 the chain is transient (Proposition 2.4). We changed b <= 1 to 0 <= b < 1: see own_tests.
- Later search: discrete-time Hawkes inhibition memory three ergodic conjecture. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes, same objects as the previous problem.
- Real-world use: Same model family as above; none found for this statement itself.
- My tests: By hand: at b = 1 the printed conjecture fails. With a = 0, b = 1, c = -1 (discriminant -23 < 0) a start (0,x,0) with x large stays 0 on one parity, and on the other parity it is a critical branching process with immigration lambda, which is never positive recurrent. So b = 1 is excluded.
- Doubt: The b = 1 argument is mine and not machine-checked.

### 3. Can a self-exciting spike process live forever with no outside input?

`critical-hawkes-existence-transient` - difficulty: hard

Let $f$ be a probability density on $(0,\infty)$ such that the random walk with steps distributed as $X_1-X_2$ ($X_1,X_2$ independent with density $f$) is transient. Let $\lambda>0$. Must there exist a stationary simple point process $N$ on $\mathbb R$ with $E\,N([0,1])=\lambda$ whose conditional intensity at time $t$, given the past of $N$, is $\int_{(-\infty,t)}f(t-s)\,N(ds)$?

- Source: https://arxiv.org/abs/1706.03975, https://arxiv.org/abs/2605.24595
- Quote: "A critical Hawkes process N with displacement density f and average intensity λ exists if and only if the symmetrized version of the displacement distribution F̃ is transient"
- Known: The "only if" half is proved in the source. Existence is known when f has a regular tail of index between 0 and 1/2 (Bremaud and Massoulie 2001). Existence in general is the open half asked here.
- Later search: critical Hawkes process existence without ancestors conjecture transient random walk displacement distribution Kirchner proof. No proof found. The 2026 paper (second source) studies random fertilities and does not settle it, as far as a text search shows.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Possible but heavy: conditional intensities of point processes are not in Mathlib and would have to be defined.
- Real-world use: Hawkes models are used for spike trains, earthquakes and finance; none found for this statement.
- My tests: By hand: finite mean delay gives a recurrent walk, so the hypothesis excludes that trivial case.

## Synchronization of coupled oscillators

### 4. Do four-state fireflies on a square grid always end up flashing together?

`firefly-four-color-grid` - difficulty: hard

Let $m,n\ge 2$ and let each cell of the $m\times n$ grid (neighbours share a side) hold a state in $\{0,1,2,3\}$. At each step, simultaneously, a cell in state 2 or 3 that has a neighbour in state 1 keeps its state, and every other cell adds 1 modulo 4. Is it true that for all $m,n$ and every starting configuration, all cells have the same state from some time on?

- Source: https://arxiv.org/abs/1610.00837
- Quote: "arbitrary initial configuration is synchronized under κ-color FCA if and only if κ = 4"
- Known: The paper proves results on finite trees and reports lattice simulations. For numbers of states other than 4 the grid claim is the easy half (non-synchronizing starts exist).
- Later search: firefly cellular automaton square lattice 4-color synchronizes every initial configuration proof Lyu conjecture grid. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. Checking finitely many grid sizes does not count.
- Lean: Yes, very easily: finite and decidable for each size.
- Real-world use: The source gives clock synchronization in distributed systems as motivation.
- My tests: Verified by exhaustive C program: true on 2x2, 2x3, 3x3, 2x5, 3x4, 2x6, 2x7. For 3, 5, 6 and 7 states a bad start exists on 2x2 or 2x3.

### 5. Do random four-state fireflies on an infinite grid form ever larger synchronized regions?

`firefly-four-color-infinite-clusters` - difficulty: hard

Give each point of $\mathbb Z^2$ an independent uniform state in $\{0,1,2,3\}$. At each step, simultaneously, a point in state 2 or 3 with one of its 4 neighbours in state 1 keeps its state, and every other point adds 1 modulo 4. Is it true that for every two neighbouring points $x,y$ the probability that $X_t(x)=X_t(y)$ tends to 1 as $t\to\infty$?

- Source: https://arxiv.org/abs/1610.00837
- Quote: "If κ = 4, then P-a.s. X t clusters"
- Known: Conjecture 1.1(i) of the source, stated there for every dimension d >= 2 and tested by simulation; we ask the plane. Agreement of neighbours implies agreement on every finite region.
- Later search: firefly cellular automaton square lattice 4-color synchronizes every initial configuration proof Lyu conjecture grid. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: product measure on a countable product and an explicit local rule.
- Real-world use: Same as the finite grid problem.
- My tests: Not tested by me; the source reports simulations.

### 6. If a network always synchronizes, does adding a hub connected to everyone keep that true?

`kuramoto-universal-vertex` - difficulty: hard

For a finite simple connected graph $G$ consider $\dot\theta_i=\sum_{j\sim i}\sin(\theta_j-\theta_i)$. Call $G$ globally synchronizing if from almost every starting point (Lebesgue measure on $[0,2\pi)^n$) all $\theta_i-\theta_j$ tend to $0$ modulo $2\pi$. If $G$ is globally synchronizing, is the graph obtained by adding one new vertex joined to every vertex of $G$ always globally synchronizing?

- Source: https://arxiv.org/abs/2511.12646
- Quote: "If we add a universal node to G, is the resulting graph still globally synchronizing?"
- Known: Proved in the source for threshold graphs. The authors expect the answer yes and say they do not know how to prove it (version 5, 2026).
- Later search: adding universal vertex cone globally synchronizing graph Kuramoto proof counterexample 2026. Still listed as open in version 5; no later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: an ODE on R^n, Lebesgue measure. A counterexample graph would need a certified stable state.
- Real-world use: Kuramoto models are used for rhythms and power grids; none found for this statement.
- My tests: Numerical: 100 random starts on each of the 579 connected graphs with 5 to 7 vertices and minimum degree at least 2; no counterexample.

### 7. How many balanced states can n coupled oscillators have?

`kuramoto-maximum-equilibria` - difficulty: hard

Let $n\ge 2$, $k_1,\dots,k_n>0$ and $\omega\in\mathbb R^n$, and suppose the system $\omega_i=\frac1n\sum_{j}k_ik_j\sin(\theta_i-\theta_j)$, $i=1,\dots,n$, has only finitely many solutions $\theta\in(\mathbb R/2\pi\mathbb Z)^n$ up to a common shift. Is their number at most $2^n-\binom{n}{n/2}$ for $n$ even and at most $2^n-\binom{n-1}{(n-1)/2}$ for $n$ odd?

- Source: https://arxiv.org/abs/1705.06568, https://arxiv.org/abs/2002.04707
- Quote: "The following suggests an upper bound on the maximum number of equilibria"
- Known: Conjecture 4.14 of the first source, which reaches these numbers for every n. Known for n = 2 and 3; the second source finds the maximum 10 for n = 4 with equal couplings by certified computation and calls n >= 4 open in general.
- Later search: maximum number of equilibria Kuramoto model five oscillators all-to-all real solutions conjecture 2^n minus binomial proof upper bound. No answer for n >= 5 found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. A single n does not count, except as a counterexample.
- Lean: Yes: a statement on real solutions of trigonometric equations.
- Real-world use: The first source links the equations to power flow in electrical grids.
- My tests: By hand: the formula gives 2, 6, 10 for n = 2, 3, 4, matching the known values. Finiteness is required because special omega give infinitely many solutions.
- Doubt: The odd case was read from a garbled PDF text and confirmed only through n = 3; check it against the PDF before posting.

## Neural codes

### 8. Can every pattern of overlapping place fields be drawn with flat-sided shapes?

`convex-code-polytopes` - difficulty: hard

For open convex sets $U_1,\dots,U_n\subseteq\mathbb R^d$ inside an open convex set $X$, the code is the set of all $\sigma\subseteq\{1,\dots,n\}$ for which some point of $X$ lies in $U_i$ exactly for $i\in\sigma$. If a code arises in this way for some $d$, does it always arise, possibly for another $d$, with $X$ and all $U_i$ interiors of convex polytopes?

- Source: https://arxiv.org/abs/2002.03542, https://arxiv.org/abs/2512.04241
- Quote: "Can every convex code be realized with convex polytopes?"
- Known: True for codes realizable in the plane. The second source (2025) still calls it a conjecture. A yes would tie convex codes to representable oriented matroids.
- Later search: convex neural code realized with convex polytopes conjecture representable oriented matroid proof. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: finite families of convex sets.
- Real-world use: Convex codes model hippocampal place cells; no practical use found.
- My tests: Trivial for n = 1, 2. Not a variant of the 50 live six-neuron codes: this is the general question.

### 9. Do abstract hyperplane arrangements leave only collapsible gaps in a neural code?

`oriented-matroid-code-links-collapsible` - difficulty: hard

Let $M$ be an oriented matroid on a finite set $E$ and let $C=\{X^+ : X \text{ a covector of } M\}$, where $X^+$ is the set of elements on which $X$ is $+$. Let $\Delta$ be the simplicial complex of all subsets of members of $C$. If $\sigma\in\Delta$ and $\sigma\notin C$, is the link of $\sigma$ in $\Delta$ always collapsible?

- Source: https://arxiv.org/abs/2002.03542
- Quote: "is linkσ (∆(L+ M)) collapsible?"
- Known: The link is always contractible, and collapsible when M is representable (both stated in the source around Question 6.7).
- Later search: oriented matroid covector code link of missing codeword collapsible Kunin Lienkaemper Rosen question answered minor-minimal oriented matroids above a code. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes, after defining oriented matroids by covector axioms (not in Mathlib) and collapses.
- Real-world use: None found.
- My tests: Not tested. Contractible but not collapsible complexes exist from 7-8 vertices on, so tiny cases say nothing.

### 10. Is there always a finite list of simplest arrangements behind a neural code?

`oriented-matroid-minimal-above-code-finite` - difficulty: hard

For codes $C\subseteq 2^{[n]}$, a trunk is $\varnothing$ or $\{c\in C:\tau\subseteq c\}$; a map of codes is a morphism if preimages of trunks are trunks, and $C$ lies below $D$ if $C$ is obtained from $D$ by a surjective morphism or a restriction to a trunk, repeated finitely often. For an oriented matroid $M$ let $L^+M$ be the code of positive parts of its covectors, and compare matroids by this order on $L^+M$. For every code $C$, are there only finitely many, up to isomorphism, minimal oriented matroids $M$ with $C$ below $L^+M$?

- Source: https://arxiv.org/abs/2002.03542
- Quote: "is the set of minor-minimal matroids above C finite?"
- Known: Question 6.4 of the source; it matters for deciding whether a code is convex.
- Later search: oriented matroid covector code link of missing codeword collapsible Kunin Lienkaemper Rosen question answered minor-minimal oriented matroids above a code. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes but long definitions.
- Real-world use: None found.
- My tests: By hand: if C lies below no oriented matroid the list is empty, so that case is trivially fine.
- Doubt: The definition of minor order must be compared word by word with section 2 of the source before posting.

### 11. Does one combinatorial test recognize the codes of a one-layer network?

`shellable-polar-complex-hyperplane-code` - difficulty: reach

For $C\subseteq 2^{[n]}$ nonempty, the polar complex $\Gamma(C)$ has one facet for each $c\in C$, namely $\{i:i\in c\}\cup\{\bar i:i\notin c\}$. A stable hyperplane code is the code of open half-spaces $H_1^+,\dots,H_n^+$ inside an open convex set $X$, where the hyperplanes that meet in $X$ meet in general position. If $\Gamma(C)$ is shellable, is $C$ always a stable hyperplane code?

- Source: https://arxiv.org/abs/1801.02304
- Quote: "Is shellability of the polar complex equivalent to the code being a stable hyperplane code?"
- Known: The converse (stable hyperplane code implies shellable) is Theorem 4 of the source. The authors think shellability is probably not enough.
- Later search: polar complex shellable neural code not stable hyperplane code counterexample oriented matroid topes shellability arXiv. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. One code with a shellable polar complex and a proof that it is not a stable hyperplane code settles it.
- Lean: Yes: finite combinatorics plus half-spaces.
- Real-world use: The source: these are the codes of one-layer feedforward networks. No practical use found.
- My tests: Not tested.
- Doubt: Probably no; a counterexample may be found quickly by computer.

### 12. Can algebra detect the neural codes that are drawn by adding one circle at a time?

`pierced-codes-term-order` - difficulty: hard

For a code $C$ on $n$ neurons with $\varnothing\in C$ and every $\{i\}\in C$, let $T_C$ be the kernel of $k[y_c: c\in C\setminus\{\varnothing\}]\to k[x_1,\dots,x_n]$, $y_c\mapsto\prod_{i\in c}x_i$. Is there for every $n$ a monomial order on the variables $y_c$, $\varnothing\ne c\subseteq[n]$, such that for every such code $C$: $C$ is 0- or 1-inductively pierced (as in Definition 2.2 of the source) if and only if the reduced Groebner basis of $T_C$ for that order has only binomials of degree at most 2?

- Source: https://arxiv.org/abs/1811.04712
- Quote: "For each n, there exists a term order such that a code is 0- or 1-inductively pierced if and only if the reduced Gröbner basis contains binomials of degree 2 or less"
- Known: Known for n = 3 (Gross, Obatake, Youngs). The necessary half in terms of generators is known for 1-pierced codes.
- Later search: inductively pierced neural codes toric ideal quadratic Groebner basis conjecture proof Gross Obatake Youngs Lienkaemper later. No proof or counterexample found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: finite for each n; Mathlib has monomial orders and some Groebner theory.
- Real-world use: None found.
- My tests: Not tested.
- Doubt: The original paper adds light assumptions on C; ours (all singletons present) must be compared with it.

### 13. Do codes built by repeated piercing have the simplest possible equations?

`pierced-codes-quadratic-basis` - difficulty: reach

Let $C$ be a code on $n$ neurons obtained from a code on one neuron by adding neuron $i$ at step $i$ as a piercing: for some partition $(\lambda,\sigma,\tau)$ of $\{1,\dots,i-1\}$ with $\sigma\cup\nu\in C_{i-1}$ for all $\nu\subseteq\lambda$, put $C_i=C_{i-1}\cup\{\sigma\cup\nu\cup\{i\}:\nu\subseteq\lambda\}$. Let $T_C$ be the kernel of $y_c\mapsto\prod_{i\in c}x_i$ on $k[y_c:c\in C\setminus\{\varnothing\}]$. Does $T_C$ always have a Groebner basis of polynomials of degree at most 2 for some monomial order?

- Source: https://arxiv.org/abs/1811.04712
- Quote: "then its toric ideal has a quadratic Gröbner basis with respect to the term order"
- Known: An earlier version of the source claimed a proof that was wrong; it is now Conjecture 4.6, with computer evidence. The source fixes a particular lexicographic order; we ask for any order, which is weaker.
- Later search: inductively pierced neural codes toric ideal quadratic Groebner basis conjecture proof Gross Obatake Youngs Lienkaemper later. No proof or counterexample found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes.
- Real-world use: None found.
- My tests: By hand: n = 1, 2 trivial (y1 y2 - y12).

## Computing with neurons

### 14. Can a spiking network pick one winner and keep it with a single helper neuron?

`winner-take-all-one-helper-neuron` - difficulty: hard

A spiking network has $n$ input neurons $x_i$, $n$ output neurons $y_i$ and one auxiliary neuron. Real weights $w(u,v)$ satisfy: $w(u,x_i)=0$; each neuron has all outgoing weights $\ge 0$ or all $\le 0$; inputs and outputs are of the first kind. Biases are real and $f:\mathbb R\to[0,1]$ is continuous, increasing, with limits 0 and 1. Inputs are fixed 0/1 values. At each step every other neuron fires, independently given the previous step, with probability $f(\sum_u w(u,v)u^{t-1}-b(v))$. The output is valid if exactly $\min(1,\sum x_i)$ outputs fire and only outputs $y_i$ with $x_i=1$. The network solves WTA$(n,t_c,t_s,\delta)$ if for all inputs and all starting states, with probability at least $1-\delta$ there is $t\le t_c$ with the output valid and unchanged at times $t,\dots,t+t_s$. For $n\ge 20$, $\delta\le\frac12$ and positive integers $t_c$ and $t_s>10\,t_c\,\ln(2t_c)/\ln n$, is it true that no such network solves WTA$(n,t_c,t_s,\delta)$?

- Source: https://arxiv.org/abs/1904.12591
- Quote: "We leave proving a more general bound as an open question"
- Known: Theorem 4.3 of the source proves it when inputs only reach their own output and outputs are not connected to each other. The authors conjecture it for all networks.
- Later search: spiking neural network winner-take-all lower bound auxiliary neurons Lynch Musco Parter follow-up conjecture single inhibitor general SNN proof 2020..2026. No follow-up found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. A better constant than 10 is welcome but not needed; one working network is a refutation.
- Lean: Yes: a finite Markov chain, quantified over real weights.
- Real-world use: The source: winner-take-all is a model of selection and attention in cortex; no practical use found.
- My tests: By hand: for one input the problem is easy, hence n >= 20.
- Doubt: The threshold formula was read from a PDF text with a broken fraction; compare with Theorem 4.3 before posting.

### 15. With two helper neurons, is picking a winner in about log n steps the best possible?

`winner-take-all-two-helpers-speed` - difficulty: hard

A spiking network has $n$ input neurons $x_i$, $n$ output neurons $y_i$ and two auxiliary neurons. Real weights $w(u,v)$ satisfy: $w(u,x_i)=0$; each neuron has all outgoing weights $\ge 0$ or all $\le 0$; inputs and outputs are of the first kind. Biases are real and $f:\mathbb R\to[0,1]$ is continuous, increasing, with limits 0 and 1. Inputs are fixed 0/1 values. At each step every other neuron fires, independently given the previous step, with probability $f(\sum_u w(u,v)u^{t-1}-b(v))$. The output is valid if exactly $\min(1,\sum x_i)$ outputs fire and only outputs $y_i$ with $x_i=1$. The network solves WTA$(n,t_c,t_s,\delta)$ if for all inputs and all starting states, with probability at least $1-\delta$ there is $t\le t_c$ with the output valid and unchanged at times $t,\dots,t+t_s$. For $n\ge 341$, $\delta\le\frac12$, positive integers $t_c\le\frac{\ln n}{30\ln\ln n}$ and $t_s\ge 32\,\ln n\cdot\ln(2t_c)$, is it true that no such network solves WTA$(n,t_c,t_s,\delta)$?

- Source: https://arxiv.org/abs/1904.12591
- Quote: "we conjecture that this result holds more generally, for any SNN with two auxiliary neurons"
- Known: Theorem 4.14 proves it for symmetric networks. A network with two inhibitors reaches order log n steps.
- Later search: spiking neural network winner-take-all lower bound auxiliary neurons Lynch Musco Parter follow-up conjecture single inhibitor general SNN proof 2020..2026. No follow-up found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes, as the previous one.
- Real-world use: As the previous one.
- My tests: Not tested.
- Doubt: The bound on t_c was a broken fraction in the text I read; ln n/(30 ln ln n) is confirmed by the inequality used in the proof outline.

### 16. How many different decisions can a neuron with pairwise input interactions make?

`quadratic-threshold-function-count` - difficulty: hard

Let $T_n$ be the number of functions $F:\{0,1\}^n\to\{-1,1\}$ of the form $F=\operatorname{sign}p$ with $p$ a real polynomial of degree at most 2 that has no zero on $\{0,1\}^n$. Let $m=1+n+\binom n2$ and $Q_n=2\sum_{i=0}^{m-1}\binom{2^n-1}{i}$. Does $T_n/Q_n$ tend to 1 as $n\to\infty$?

- Source: https://arxiv.org/abs/2610.34378, https://arxiv.org/abs/1803.10868
- Quote: "The stronger question concerns the count itself. Does Tn,d ∼ Qn,d hold for every sequence 2 ≤ d < n/2?"
- Known: T_n <= Q_n always, and the logarithms agree to leading order (Baldi and Vershynin). The ratio is known to tend to 1 for degree 1 and for degree at least n/2 (first source, 2026). The source asks it for all degrees between 2 and n/2; we take degree 2.
- Later search: Baldi Vershynin polynomial threshold functions number conjecture T(n,d) asymptotically equal Cover bound quadratic threshold functions proof 2026. Still open in the October 2026 paper; no later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes, very well: a counting statement.
- Real-world use: Counts how many functions a polynomial threshold unit can store; no practical use found.
- My tests: Not tested. Not a check of small n: the claim is a limit.

## Mean-field neuron equations

### 17. Can a network of integrate-and-fire neurons have three different resting activity levels?

`integrate-and-fire-at-most-two-steady-states` - difficulty: reach

For real $V_R<V_F$ and $b>0$ put $I(N)=\int_0^\infty e^{-s^2/2}\,\frac{e^{s(V_F-bN)}-e^{s(V_R-bN)}}{s}\,ds$. Steady states of the noisy leaky integrate-and-fire equation with diffusion 1 correspond to solutions $N>0$ of $N\,I(N)=1$. Does this equation have at most two solutions for all $V_R<V_F$ and $b>0$?

- Source: https://arxiv.org/abs/1010.4683, https://arxiv.org/abs/2501.06015
- Quote: "is it possible to have triple or more steady states?"
- Known: For b <= 0 there is exactly one. For b > 0 there can be none, one or at least two (first source; the 2025 survey only says at least two).
- Later search: NNLIF number of steady states at most two proof three steady states excitatory. No proof found. A 2024 paper (arXiv 2401.13534, seen only in search results) says the maximum of two is clear numerically. One snippet of a thesis mentions "at least 2 or 3"; not checked.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. Three solutions for one explicit parameter choice settle it.
- Lean: Yes, very well: a one-variable integral equation.
- Real-world use: The equation is a standard model of cortical network activity; none found for this count.
- My tests: Numerical: 6000 random (V_R,V_F,b): 0, 1 or 2 solutions (2069, 2893, 1038 cases), never 3.

### 18. Can inhibition with a delay make a neuron network oscillate forever?

`integrate-and-fire-delay-periodic` - difficulty: hard

Are there $V_R<V_F$, $b<0$, $d>0$, a nonconstant periodic continuous $N\ge 0$ and a function $p\ge 0$, periodic in $t$ with the same period and with $\int_{-\infty}^{V_F}p(v,t)\,dv=1$, solving $\partial_t p+\partial_v[(-v+bN(t-d))p]-\partial_{vv}p=N(t)\,\delta_{V_R}$ on $v<V_F$ in the sense of distributions, with $p(V_F,t)=0$ and $N(t)=-\partial_v p(V_F,t)$?

- Source: https://arxiv.org/abs/2501.06015, https://arxiv.org/abs/2606.17611, https://arxiv.org/abs/2612.15302
- Quote: "no analytical existence result was ever achieved for periodic solutions of (NNLIF)"
- Known: Seen in simulations for over twenty years. A simplified delay equation has periodic solutions; for large delay, solutions follow an alternating pattern in an averaged local sense (second source). Without delay every inhibitory solution relaxes to rest (third source, December 2026, preprint).
- Later search: delayed NNLIF periodic solutions existence proof strongly inhibitory Hopf bifurcation integrate-and-fire Fokker-Planck delay 2025 2026. No existence proof for the full equation found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. Existence for a single choice of parameters is enough.
- Lean: Statable, but the weak form of the equation must be written by hand.
- Real-world use: Brain rhythms from delayed inhibition are the motivation given in the survey; no practical use found.
- My tests: By hand: d = 0 is excluded by the third source, so the delay is needed.

### 19. Does the voltage-conductance model of a neuron network really have repeating rhythms?

`voltage-conductance-periodic` - difficulty: hard

Take $g_L,V_F,V_E,\sigma_E>0$ with $V_F<V_E$, $s_0,S_E\ge 0$, $a(N)=a_0+a_1N$ with $a_0>0$, $a_1\ge0$, $J_v=-g_Lv+g(V_E-v)$ and $g_F=g_LV_F/(V_E-V_F)$. Consider $\partial_t\rho+\partial_v(J_v\rho)+\partial_g\big(\frac{s_0+S_EN(t)-g}{\sigma_E}\rho\big)-\frac{a(N(t))}{\sigma_E}\partial_{gg}\rho=0$ for $0<v<V_F$, $g>0$, with $N(t)=\int_0^\infty J_v(V_F,g)\,\rho(V_F,g,t)\,dg$, $\rho=0$ at $v=0$ and $v=V_F$ for $g\le g_F$, equal fluxes $J_v\rho$ at $v=0$ and $v=V_F$ for $g>g_F$, zero flux at $g=0$, and $\rho\ge0$ of total mass 1. Do parameters exist for which there is a weak solution periodic in time with $N$ nonconstant?

- Source: https://arxiv.org/abs/2501.06015, https://arxiv.org/abs/1310.2742
- Quote: "It is an open problem to show the existence of periodic solutions in this model even if numerically observed by multiple authors"
- Known: Periodic firing is seen numerically. For small S_E there is a unique, linearly stable steady state (Fonte Sanchez and Mischler, in the survey).
- Later search: voltage-conductance kinetic system integrate-and-fire periodic solutions existence OR blow-up proof Perthame Salort 2024 2025 2026. Only results for simplified one-variable versions found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Hard to state faithfully: weak solutions of a degenerate kinetic equation with a boundary trace.
- Real-world use: The model was built to simulate visual cortex; none found for this statement.
- My tests: By hand: S_E small cannot work (convergence to rest nearby).
- Doubt: Weakest candidate for Lean.

### 20. Can a neuron network pulse with a rhythm unrelated to the rest time of its neurons?

`elapsed-time-incommensurable-period` - difficulty: reach

Are there $\sigma>0$, a continuously differentiable $\varphi:[0,\infty)\to[p_0,p_1]$ with $0<p_0\le p_1$, and a bounded measurable periodic $N:\mathbb R\to(0,\infty)$, not almost everywhere constant, with $\int_{t-\sigma}^tN(s)\,ds+\frac{N(t)}{\varphi(N(t))}=1$ for almost every $t$, whose least period $T$ satisfies $T/\sigma\notin\mathbb Q$?

- Source: https://arxiv.org/abs/2103.10737, https://arxiv.org/abs/2501.06015
- Quote: "to find periodic solutions with a period other than a multiple of"
- Known: Solutions of period sigma and 2 sigma are built in the first source; the survey repeats that only multiples of sigma are known.
- Later search: elapsed time neuron model periodic solutions period multiple of refractory delay equation existence 2024 2025 2026. No later construction found. Not read: arXiv 1109.3014, which builds explicit periodic families in a related model.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: a scalar integral equation.
- Real-world use: None found.
- My tests: By hand: a rational ratio such as T/sigma = 2/3 follows from a known solution by replacing sigma with sigma + T and rescaling, so we ask for an irrational ratio. Continuous N seems impossible (multiply by N and integrate), so jumps are allowed.
- Doubt: The irrational requirement is my sharpening, not the wording of the source.

### 21. Is the more active of the two resting states of this neuron network stable?

`integrate-and-fire-upper-state-stable` - difficulty: reach

Let $w(x)=x+\frac{x^2}2+\log(1-x)$ and, for $\alpha>0$ and $\Re z>-\alpha^2$, $F(\alpha,z)=\int_0^1\Big[(1-x)^{z-1}-\alpha^2\,\frac{2-2(1-x)^z-2xz-(1-x)^zx^2(1-z)z}{(1-x)(1-z)z(1+z)}\Big]e^{\alpha^2w(x)}\,dx$ (values at $z=0,1$ by continuity). If $F(\alpha,0)>0$, is $F(\alpha,z)\ne0$ for every $z$ with $\Re z\ge0$?

- Source: https://arxiv.org/abs/2002.08649
- Quote: "We conjecture that λ′α1 > 0 and that λ′α2 < 0"
- Known: For jump rate x^2, drift -x and strong coupling there are exactly two nonzero invariant laws, alpha_1 < alpha_* < alpha_2, and F(alpha,0) > 0 exactly when alpha > alpha_*. Zeros of F decide their stability. Conjecture 4.5 of the source says that alpha_1 is unstable and alpha_2 stable.
- Later search: mean-field integrate-and-fire neurons bistability f(x)=x^2 b(x)=-x stability invariant measures Cormier conjecture proof Robert Touboul 2024 2025 2026. No later proof found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes, very well: an explicit integral with a complex parameter.
- Real-world use: None found.
- My tests: Numerical winding number on the half disc Re z > 0, |z| < 40: no zero for alpha = 1.6, 2, 3, 5; exactly one for 0.6, 0.9, 1, 1.3 (alpha_* is near 1.4). This agrees with the conjecture.
- Doubt: The two signs printed in Conjecture 4.5 are the opposite of the sentence that follows it under definition (2.7); we use the sentence.

### 22. Can strong electrical coupling give a noisy neuron population several resting states?

`fitzhugh-nagumo-several-steady-states` - difficulty: reach

For $a,b,\varepsilon>0$ and $\lambda,I_0\in\mathbb R$ consider probability densities $f$ on $\mathbb R^2$ with finite first moment $J=\int v f\,dx\,dv$ solving $\partial_x((ax-bv)f)+\partial_v\big((v(v-\lambda)(v-1)+x+\varepsilon(v-J)+I_0)f\big)+\partial_{vv}f=0$, in the sense of distributions. Are there parameters for which this equation has at least two solutions?

- Source: https://arxiv.org/abs/1503.00492, https://arxiv.org/abs/1804.06758
- Quote: "existence and stability of a periodic solution or distinct and multiple stationary solutions constitute"
- Known: A solution always exists, and it is unique for weak coupling (first source). The second source describes the limit of infinitely strong coupling.
- Later search: kinetic FitzHugh-Nagumo McKean-Vlasov existence periodic solution strong coupling proof multiple stationary solutions 2023 2024 2025 2026 arXiv. No proof found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. One explicit parameter choice is enough.
- Lean: Yes, with distributional derivatives written by hand.
- Real-world use: None found.
- My tests: By hand: a symmetric choice of the cubic suggests a pair of mirror solutions, so the answer is probably yes.
- Doubt: The coupling is written here with the attractive sign, as in the particle system (1.1) of the source; formula (1.4) of the source prints the opposite sign, which looks like a misprint.

### 23. Does a very explosive spike mechanism prevent runaway activity in a neuron network?

`superlinear-integrate-and-fire-fast-drift` - difficulty: reach

Let $h:\mathbb R\to\mathbb R$ be smooth with $h(x)=-x$ for $x\le-1$ and $h(x)=e^{x^2}$ for $x\ge1$. For every $b\in\mathbb R$ and every smooth compactly supported probability density $u_0$, is there $u\ge0$ on $[0,\infty)\times\mathbb R$ with $\int u(t,x)\,dx=1$ and $N\in L^1_{loc}([0,\infty))$, $N(t)=\lim_{x\to\infty}h(x)u(t,x)$ for almost every $t$, solving $\partial_tu+\partial_x((h(x)+bN(t))u)-\partial_{xx}u=N(t)\delta_0$ in the sense of distributions with $u(0)=u_0$?

- Source: https://arxiv.org/abs/2610.41497
- Quote: "In this setting, it is not known whether solutions remain global for every"
- Known: Proved in the source (2026) for drifts growing at most exponentially. With a finite firing threshold instead, solutions can blow up for b > 0.
- Later search: superlinear integrate-and-fire Fokker-Planck firing at infinity periodic solutions inhibitory OR global existence h(x)=e^{x^2} Rieutord Perthame Salort 2026. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Statable with weak solutions written by hand.
- Real-world use: The source: superlinear drifts fit recorded neurons best; none found for this statement.
- My tests: Not tested.

### 24. Can strong inhibition without any delay make a neuron network oscillate?

`superlinear-integrate-and-fire-periodic` - difficulty: hard

Is there a smooth $h:\mathbb R\to\mathbb R$ with $h(x)+x$ bounded and $h'(x)\to-1$ as $x\to-\infty$, $h,h'>0$ for large $x$, $\int^\infty dx/h(x)<\infty$ and $h'/(1+|h|)$ bounded on $[0,\infty)$, a number $b<0$, a nonconstant periodic continuous $N\ge0$ and $u\ge0$ with the same time period and $\int u(t,x)\,dx=1$, such that $\partial_tu+\partial_x((h(x)+bN(t))u)-\partial_{xx}u=N(t)\delta_0$ in the sense of distributions and $N(t)=\lim_{x\to\infty}h(x)u(t,x)$?

- Source: https://arxiv.org/abs/2610.41497
- Quote: "numerical simulations reveal the emergence of periodic solutions even without delay"
- Known: Seen in simulations; the source calls the theory largely open. For the model with a finite threshold and no delay such oscillation is excluded (arXiv 2612.15302, preprint).
- Later search: superlinear integrate-and-fire Fokker-Planck firing at infinity periodic solutions inhibitory OR global existence h(x)=e^{x^2} Rieutord Perthame Salort 2026. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: As the previous one.
- Real-world use: None found.
- My tests: Not tested.
- Doubt: The authors announce forthcoming work on periodic solutions for b > 0, not for b < 0.

## Neural fields and waves

### 25. Is the travelling wave in a sheet of neurons with nearby excitation and distant inhibition unique?

`neural-field-front-unique` - difficulty: hard

Let $K$ be continuous, even, integrable with $\int K=1$, $|K(x)|\le Ce^{-\rho|x|}$, $K>0$ on $(-M,M)$ and $K<0$ for $|x|>M$. Let $0<\theta<\frac12$, $\tau>0$ and let $S$ be smooth and nondecreasing with $S=0$ on $(-\infty,\theta]$, $S=1$ on $[\theta+\tau,\infty)$, $S'>0$ on $(\theta,\theta+\tau)$, and exactly one fixed point in $(0,1)$. A front is a pair $(U,\mu)$, $\mu>0$, with $\mu U'+U=K*S(U)$, $U(-\infty)=0$, $U(\infty)=1$ and $U'>0$ wherever $\theta\le U\le\theta+\tau$. Do any two fronts have the same speed and differ only by a shift?

- Source: https://arxiv.org/abs/1810.05142
- Quote: "We suspect uniqueness holds since it holds for all thresholds and lateral inhibition kernels in the Heaviside case"
- Known: True for a step function in place of S, and for small tau (source). For K >= 0 it is classical (Ermentrout and McLeod).
- Later search: neural field equation uniqueness of traveling front sigmoidal firing rate lateral inhibition kernel stability pulse smooth firing rate existence proof. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: a convolution equation on the line.
- Real-world use: Waves of activity are observed in cortex; no practical use found.
- My tests: Not tested.

### 26. Can a travelling brain wave carry a separate active patch ahead of or behind its front?

`neural-field-front-with-island` - difficulty: reach

Let $K$ be continuous, even, integrable with $\int K=1$, $|K(x)|\le Ce^{-\rho|x|}$, $K>0$ on $(-M,M)$ and $K<0$ for $|x|>M$, and let $0<\theta<\frac12$, $\mu>0$. Can there be a bounded $U$ with $\mu U'(z)+U(z)=\int_{\{y:U(y)>\theta\}}K(z-y)\,dy$, $U(-\infty)=0$ and $U(\infty)=1$, for which $\{U>\theta\}$ is a union of at least two disjoint nonempty open intervals with $\{U<\theta\}$ meeting every gap between them?

- Source: https://arxiv.org/abs/1810.05142
- Quote: "traveling fronts exist with disconnected super threshold regions; it is even unsolved in the"
- Known: Fronts with a half-line as active region exist and are unique for each kernel of this type. The source calls the disconnected case wide open.
- Later search: traveling front neural field Heaviside firing rate disconnected superthreshold region existence lateral inhibition kernel multiple threshold crossings proof. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. One kernel and threshold with such a front settle it.
- Lean: Yes.
- Real-world use: None found.
- My tests: Numerical: 2272 random geometries with one extra patch ahead of the front, for kernels made of four point masses (a limit of the allowed kernels): none works. Patches behind the front were not tested.
- Doubt: A counterexample by computer search is possible.

## Synaptic plasticity

### 27. Does this simple brain-like learning rule always find the main directions in its data, at any learning speed ratio?

`hebbian-antihebbian-global-stability` - difficulty: hard

Let $A$ be a symmetric positive definite $n\times n$ matrix with eigenvalues $\lambda_1\ge\dots\ge\lambda_n$, $1\le k<n$, $\lambda_k>\lambda_{k+1}$ and $0<\tau<\frac12$. Let $W(t)\in\mathbb R^{k\times n}$ and $M(t)$ symmetric positive definite $k\times k$ solve $\frac12\dot W=M^{-1}WA-W$, $\tau\dot M=M^{-1}WAW^\top M^{-1}-M$. For Lebesgue-almost every starting pair $(W_0,M_0)$, does $F^\top F$ with $F=M^{-1}W$ converge to the orthogonal projection onto the span of the top $k$ eigenvectors of $A$?

- Source: https://arxiv.org/abs/2601.13170
- Quote: "We conjecture that global convergence holds for all 0 < τ ≤ 12 , with dynamics exhibiting a"
- Known: Proved in the source (January 2026) for tau = 1/2. For tau <= 1/2 the only linearly stable rest points are the desired ones (Pehlevan and others).
- Later search: Hebbian/anti-Hebbian network principal subspace global convergence timescale tau similarity matching ODE proof 2026 Pehlevan arXiv. No later answer found.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. A proof for one tau other than 1/2 does not count.
- Lean: Yes: a matrix differential equation.
- Real-world use: The rule is an online form of principal component analysis; the source mentions neuromorphic computing.
- My tests: Numerical, n = 4, k = 2, tau = 0.05, 0.2, 0.4: 9 of 15 random runs finished and all approached the right projection; in the other 6 my integrator broke down (stiff start), which says nothing.

## Threshold-linear networks

### 28. How many stable memories can a symmetric network of n simple neurons hold?

`symmetric-threshold-linear-memory-growth` - difficulty: hard

For a symmetric real $n\times n$ matrix $W$ with zero diagonal, consider $\dot x_i=-x_i+\max(0,\sum_jW_{ij}x_j+1)$. Let $M(n)$ be the largest number of asymptotically stable fixed points over all such $W$ for which it is finite. Does $M(n)^{1/n}$ tend to $2$ as $n\to\infty$?

- Source: https://arxiv.org/abs/1512.00897
- Quote: "this upper bound is not necessarily tight"
- Known: M(n) <= C(n, floor(n/2)) by the source, which asks whether this is reached. Independent blocks give M(a+b) >= M(a)M(b), so the limit exists, and it is at least 3^(1/3) = 1.442.
- Later search: symmetric threshold-linear network maximum number of stable fixed points Sperner antichain Curto Morrison bound tight permitted sets; Bomze Schachinger Ullrich number of evolutionarily stable strategies lower bound asymptotics exponential growth rate symmetric payoff matrix strict local maximizers standard quadratic 1.4933 upper bound open. Not settled in what I found. A closely related count (strict local solutions of the standard quadratic problem) has lower bound about 1.4933^n; I think it transfers, not checked.
- What counts: A Lean proof (no sorry, standard axioms) of the statement or of its negation. 
- Lean: Yes: finite-dimensional algebra and a limit.
- Real-world use: None found.
- My tests: By hand: the source question "is C(n, n/2) reached for each n" is already no at n = 4 (all three pairs inside a triple cannot be stable together), so we ask for the growth rate. Numerical hill climbing gives 3, 4, 6, 9 for n = 3, 4, 5, 6.
- Doubt: The growth-rate form is mine, not a quotation.
