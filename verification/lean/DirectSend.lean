-- A selector consumes the only argument. The dispatch premise covers
-- adapters and method_missing. No conclusion about lookup or rename.
namespace Sigfactory.DirectSend

structure Entry where
  required : Nat
  supplied : Nat
  bodyRuns : Prop
  binds : bodyRuns → required ≤ supplied

theorem noEntry (e : Entry) (direct : e.supplied = 0)
    (mandatory : 0 < e.required) : ¬ e.bodyRuns := by
  intro runs
  have enough := e.binds runs
  omega

-- Removing this edge leaves every other way of entering the body.
theorem retain (e : Entry) (other : Prop) (direct : e.supplied = 0)
    (mandatory : 0 < e.required) : (e.bodyRuns ∨ other) ↔ other := by
  simp [noEntry e direct mandatory]

end Sigfactory.DirectSend
