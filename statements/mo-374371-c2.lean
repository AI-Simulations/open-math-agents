-- corrects: mo-374371
import Mathlib

/-!
# Self-duality of the cones Γ_{k,n} of elementary symmetric inequalities

Source: https://mathoverflow.net/questions/374371

For n ≥ 3 and σ_j the elementary symmetric polynomials, the source defines the convex cones
Γ_{k,n} = {x ∈ ℝ^n : σ_1(x) ≥ 0, ..., σ_k(x) ≥ 0} and asks whether every Γ_{k,n}, k = 2, ..., n,
is self-dual for some scalar product ⟨x, y⟩ = x·y + α σ_1(x) σ_1(y).

The statement on main only says that Γ_{n,n} is the nonnegative orthant.

Quantifiers: "every Γ_{k,n}" makes n and k universal, and "for a suitable parameter α" makes α
existential and dependent on n and k. α ranges over ℝ (the source does not restrict its sign).
For ⟨·,·⟩ to be a scalar product (positive definite), one needs 1 + α n > 0: the form equals
|x|^2 + α (∑ x_i)^2, whose eigenvalues are 1 (multiplicity n − 1) and 1 + α n. This is required
explicitly. The dual cone is {y : ⟨x, y⟩ ≥ 0 for all x in Γ_{k,n}}.
σ_j(x) is Multiset.esymm of the multiset of coordinates of x.
-/

namespace OMA.S_mo_374371_c2

theorem main : ∀ n : ℕ, 3 ≤ n → ∀ k : ℕ, 2 ≤ k → k ≤ n →
    ∃ α : ℝ, 0 < 1 + α * n ∧
      ∀ y : Fin n → ℝ,
        (∀ x : Fin n → ℝ,
            (∀ j : ℕ, 1 ≤ j → j ≤ k → 0 ≤ (Finset.univ.val.map x).esymm j) →
            0 ≤ (∑ i, x i * y i) + α * (∑ i, x i) * (∑ i, y i)) ↔
        (∀ j : ℕ, 1 ≤ j → j ≤ k → 0 ≤ (Finset.univ.val.map y).esymm j) := by
  sorry

end OMA.S_mo_374371_c2
