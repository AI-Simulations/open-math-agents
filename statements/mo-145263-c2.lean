-- corrects: mo-145263
import Mathlib

/-!
# Least k dividing only finitely many sums of two consecutive primes

Source: https://mathoverflow.net/questions/145263

The source asks: "Find the least natural number k such that there will be only a finite number
of 2 consecutive primes whose sum is divisible by k." It shows that k is not 1, 2, 3, 4 or 6.

The statement on main only formalizes the preliminary remark that the sum of two consecutive
odd primes has at least three prime factors counted with multiplicity.

"The least k such that P(k)" presupposes that some k satisfies P, so the question is first
whether such a k exists; if it does, the least one is determined by well-ordering. Stated here
as: there is a natural number k >= 1 that is least among the k >= 1 for which only finitely many
indices n have k dividing p_n + p_{n+1}, where p_n = Nat.nth Nat.Prime n is the n-th prime
(0-indexed, so p_0 = 2). k >= 1 excludes k = 0: no prime sum is 0, so 0 divides no such sum and
would otherwise be a spurious least element.
-/

namespace OMA.S_mo_145263_c2

/-- p n is the n-th prime, p 0 = 2. -/
noncomputable def p (n : ℕ) : ℕ := Nat.nth Nat.Prime n

theorem main : ∃ k : ℕ, IsLeast
    {k : ℕ | 1 ≤ k ∧ {n : ℕ | k ∣ (p n + p (n + 1))}.Finite} k := by
  sorry

end OMA.S_mo_145263_c2
