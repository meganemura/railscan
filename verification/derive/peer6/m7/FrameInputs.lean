import Lean.Data.Json
namespace FrameInputs

inductive Value where
  | book | sym | str | data | safe | other
  deriving DecidableEq, Lean.FromJson

structure Site where
  ids : List Value
  src : Option Value
  target : Option Value
  attrs : Bool
  deriving Lean.FromJson

def accepts (c : Site) : Bool :=
  decide ((c.ids = [.sym] ∧ c.src = none ∧ c.target = none) ∨
    (c.ids = [.book,.sym] ∧ c.src = none ∧ c.target = none ∧ c.attrs = false) ∨
    (c.ids = [.str] ∧ c.attrs = false ∧
      ((c.src = none ∧ c.target = none) ∨ (c.src = some .str ∧ c.target = some .str))))

inductive Strategy where
  | join | record

inductive Dispatch : List Value → Strategy → Prop where
  | symbol : Dispatch [.sym] .join
  | string : Dispatch [.str] .join
  | record : Dispatch [.book,.sym] .record

structure Api (makeId : List Value → Strategy → Value → Prop)
    (url : Option Value → Option Value → Prop)
    (tag : Value → Option Value → Option Value → Bool → Value → Prop) : Prop where
  identifier : ∀ ids s v, Dispatch ids s → makeId ids s v → v = .str
  source : ∀ x y, (x = none ∨ x = some .str) → url x y → (y = none ∨ y = some .str)
  result : ∀ i u t a v, i = .str → (u = none ∨ u = some .str) →
    (t = none ∨ t = some .str) → tag i u t a v → v = .safe

theorem domain (ok : accepts c = true) :
    (∃ s, Dispatch c.ids s) ∧ (c.src = none ∨ c.src = some .str) ∧
    (c.target = none ∨ c.target = some .str) := by
  simp only [accepts,decide_eq_true_eq] at ok
  rcases ok with ⟨a,b,d⟩|⟨a,b,d,_⟩|⟨a,_,h⟩
  · exact ⟨⟨.join,a.symm ▸ Dispatch.symbol⟩,.inl b,.inl d⟩
  · exact ⟨⟨.record,a.symm ▸ Dispatch.record⟩,.inl b,.inl d⟩
  · refine ⟨⟨.join,a.symm ▸ Dispatch.string⟩,?_⟩
    rcases h with ⟨b,d⟩|⟨b,d⟩
    · exact ⟨.inl b,.inl d⟩
    · exact ⟨.inr b,.inr d⟩

theorem sound (api : Api makeId url tag) (ok : accepts c = true)
    (selected : Dispatch c.ids s) (made : makeId c.ids s i)
    (resolved : url c.src u) (normal : tag i u c.target c.attrs v) : v = .safe :=
  api.result i u c.target c.attrs v (api.identifier _ _ _ selected made)
    (api.source _ _ (domain ok).2.1 resolved) (domain ok).2.2 normal

example : accepts ⟨[.sym,.book],none,none,false⟩ = false := by decide
#print axioms sound
end FrameInputs

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let sites ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List FrameInputs.Site))
  IO.println (Lean.toJson (sites.map FrameInputs.accepts)).compress
