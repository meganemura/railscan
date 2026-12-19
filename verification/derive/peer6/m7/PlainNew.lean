import Lean.Data.Json
open Lean
namespace PlainNew
structure Entry where
  owner : String
  results : List String
  deriving FromJson

def check (r : Entry) := !r.results.isEmpty && r.results.all (· == r.owner)

-- Normal construction discards the initializer's value.
inductive New {S V : Type} (alloc : S → V → S → Prop)
    (init : S → V → V → S → Prop) : S → V → S → Prop
  | normal : alloc s v u → init u v ignored t → New alloc init s v t

theorem result {S V : Type} {s t : S} {v : V} {alloc : S → V → S → Prop} {init : S → V → V → S → Prop}
    {has : S → V → String → Prop}
    (ok : check r = true) (fresh : ∀ s v u, alloc s v u → has u v r.owner)
    (keep : ∀ u v x t, has u v r.owner → init u v x t → has t v r.owner)
    (run : New alloc init s v t) :
    r.results ≠ [] ∧ ∀ ty ∈ r.results, has t v ty := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,beq_iff_eq] at ok
  refine ⟨by simpa using ok.1,?_⟩
  intro ty h
  rw [ok.2 _ h]
  cases run with
  | normal a i => exact keep _ _ _ _ (fresh _ _ _ a) i
#print axioms result
end PlainNew
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List PlainNew.Entry)
    | throw (IO.userError "bad entries")
  IO.println (toJson (rows.map PlainNew.check)).compress
