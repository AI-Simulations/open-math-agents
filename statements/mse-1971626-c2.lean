-- corrects: mse-1971626
import Mathlib

/-!
# Carmichael's totient function conjecture

Source: https://math.stackexchange.com/questions/1971626

The post asks about the state of Carmichael's totient function conjecture, which
the answer states as: for each n there is an integer m ≠ n with φ(m) = φ(n).
The catalogue entry states the same conjecture ("prove or disprove") and adds that
m is a positive integer, so 0 < m is required explicitly.
Stated here in the positive direction: every positive n has another positive preimage
under Euler's totient.
-/

namespace OMA.S_mse_1971626_c2

theorem main : ∀ n : ℕ, 0 < n → ∃ m : ℕ, 0 < m ∧ m ≠ n ∧ m.totient = n.totient := by
  sorry

end OMA.S_mse_1971626_c2
