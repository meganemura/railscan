import Lean.Data.Json
namespace ViewOverlay

-- All candidates have the same base. None means a conflict, not a
-- reversion to the original declaration.
def choose (base a b : String) : Option String :=
  if a = base then some b else if b = base ∨ a = b then some a else none

theorem left {o a b s} (ok : choose o a b = some s) (edit : a ≠ o) : s = a := by
  unfold choose at ok
  split at ok
  · contradiction
  · split at ok <;> simp_all

theorem right {o a b s} (ok : choose o a b = some s) (edit : b ≠ o) : s = b := by
  unfold choose at ok
  split at ok
  · exact (Option.some.inj ok).symm
  · split at ok
    next h => exact (Option.some.inj ok).symm.trans (h.resolve_left edit)
    contradiction

theorem safe {o a b s : String} {P : String → Prop}
    (ok : choose o a b = some s)
    (unchanged : a = o → b = o → P o)
    (one : a ≠ o → P a) (two : b ≠ o → P b) : P s := by
  by_cases ha : a = o
  · by_cases hb : b = o
    · have h := unchanged ha hb
      simp [choose,ha,hb] at ok
      rwa [← ok]
    · rw [right ok hb]; exact two hb
  · rw [left ok ha]; exact one ha

theorem conflict {o a b : String} (ha : a ≠ o) (hb : b ≠ o) (diff : a ≠ b) :
    choose o a b = none := by simp [choose,ha,hb,diff]

#print axioms safe
end ViewOverlay

open Lean ViewOverlay
def main (args : List String) : IO Unit := do
  let .ok cases := Json.parse (← IO.FS.readFile args.head!) >>=
      fromJson? (α := List (String × String × String))
    | throw (IO.userError "invalid cases")
  IO.println (toJson (cases.map (fun (o,a,b) => choose o a b))).compress
