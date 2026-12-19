import Lean.Data.Json
namespace BlockFrame

-- The private caller block is separate from the rest of the frame.
-- An ordinary transition can change state, invoke a fresh closure,
-- return, or raise. It has no access to that hidden block.
variable {B S V : Type}
structure Machine (B S V : Type) where
  ordinary : String → S → S → Prop
  sensitive : B → String → S → S → Prop
  finish : S → V → Prop

inductive Run (m : Machine B S V) (sites : List String) (b : B) : S → V → Prop where
  | done : m.finish s v → Run m sites b s v
  | step : key ∈ sites → m.ordinary key s t → Run m sites b t v → Run m sites b s v
  | access : key ∈ sites → key ≠ "ordinary" → m.sensitive b key s t →
      Run m sites b t v → Run m sites b s v

def closed (sites : List String) := sites.all (· == "ordinary")

theorem swap {m : Machine B S V} {sites b s v}
    (safe : closed sites = true) (run : Run m sites b s v) (other : B) :
    Run m sites other s v := by
  induction run with
  | done h => exact .done h
  | step member e _ ih => exact .step member e ih
  | access member ne _ _ _ =>
    simp only [closed,List.all_eq_true,beq_iff_eq] at safe
    exact False.elim (ne (safe _ member))

theorem result {m : Machine B S V} {sites absent s}
    (safe : closed sites = true) (P : V → Prop)
    (base : ∀ v, Run m sites absent s v → P v) :
    ∀ b v, Run m sites b s v → P v :=
  fun _ _ h => base _ (swap safe h absent)

def observes : Machine Bool (Option Bool) Bool where
  ordinary := fun _ _ _ => False
  sensitive := fun b _ s t => s = none ∧ t = some b
  finish := fun s v => s = some v

example : Run observes ["super"] true none true ∧
    ¬ Run observes ["super"] false none true := by
  constructor
  · exact .access List.mem_cons_self (by decide) ⟨rfl,rfl⟩ (.done rfl)
  · intro h
    cases h with
    | done e => cases e
    | step _ e => cases e
    | access _ _ e r =>
      change _ ∧ _ at e
      rw [e.2] at r
      cases r with
      | done e => cases e
      | step _ e => cases e
      | access _ _ e => cases e.1

#print axioms result
end BlockFrame
open Lean BlockFrame
def main (args : List String) : IO Unit := do
  let .ok ss := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List (List String))
    | throw (IO.userError "invalid sites")
  IO.println (toJson (ss.map closed)).compress
