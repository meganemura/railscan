namespace QuiescentLoop

-- A deterministic round must include all dependencies, including
-- receiver identity, argument bindings and outstanding callbacks.
variable {S : Type} (step : S → S) (extent : S → Nat)

def run (fuel index : Nat) (state : S) : Option S :=
  if index < extent state then
    match fuel with
    | 0 => none
    | n+1 => run n (index+1) (step state)
  else some state

theorem skip (s : S) (fixed : step s = s) (n i : Nat)
    (enough : extent s ≤ i + n) : run step extent n i s = some s := by
  induction n generalizing i with
  | zero =>
    rw [run]
    split
    · omega
    · rfl
  | succ n ih =>
    rw [run]
    split
    · simp only [fixed]
      apply ih
      omega
    · rfl

end QuiescentLoop

namespace StablePush

-- A sole fixed-value append to a cell disjoint from both the
-- iterator and the guard. The external proof must establish that
-- neither those identities nor the appended value can change.
def repeatPush {A : Type} (x : A) : Nat → List A → List A
  | 0, dest => dest
  | n+1, dest => repeatPush x n (dest ++ [x])

theorem bulk {A : Type} (x : A) (n : Nat) (dest : List A) :
    repeatPush x n dest = dest ++ List.replicate n x := by
  induction n generalizing dest with
  | zero => simp [repeatPush]
  | succ n ih =>
    rw [repeatPush, ih, List.append_assoc, List.replicate_succ]
    rfl

end StablePush
