import Lean.Data.Json
namespace ViewProjection

structure Row where
  active : List Bool
  unique : Bool
  shape : Bool
  provider : String
  original : String
  deriving Lean.FromJson

def eligible (r : Row) :=
  !r.active.isEmpty && r.active.all id && r.unique && r.shape

def emit (r : Row) := if eligible r then r.provider else r.original

theorem covered {r} (changed : emit r ≠ r.original) :
    r.active ≠ [] ∧ (∀ a ∈ r.active, a = true) ∧ r.unique ∧ r.shape := by
  have yes : eligible r := by
    apply Classical.byContradiction
    intro h
    simp [emit,h] at changed
  simp [eligible,List.all_eq_true] at yes
  exact ⟨yes.1.1.1,(by intro a h; cases a; exact (yes.1.1.2 h).elim; rfl),yes.1.2,yes.2⟩

-- A normal invocation in each represented context must resolve to the
-- provider and preserve its input domain. No such fact follows from lookup alone.
theorem transport {r : Row} {V : Type} (holds : String → V → Prop)
    (normal : Nat → V → Prop) (source : V → Prop)
    (dispatch : ∀ i, r.active[i]? = some true → r.unique → r.shape →
      ∀ v, normal i v → source v)
    (safe : ∀ v, source v → holds r.provider v)
    (changed : emit r ≠ r.original) {i v} (site : i < r.active.length)
    (call : normal i v) : holds (emit r) v := by
  obtain ⟨_,all,u,s⟩ := covered changed
  have eq : emit r = r.provider := by
    unfold emit at *
    split <;> simp_all
  rw [eq]
  apply safe
  apply dispatch i _ u s v call
  rw [List.getElem?_eq_getElem site,all _ (List.getElem_mem site)]
#print axioms transport
end ViewProjection

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ViewProjection.Row))
  IO.println (Lean.toJson (rs.map ViewProjection.emit)).compress
