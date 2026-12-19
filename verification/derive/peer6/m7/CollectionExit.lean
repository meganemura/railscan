import Std
namespace CollectionExit
inductive Kind where
  | proxy | relation
  deriving DecidableEq

structure Collection (α : Type) where
  kind : Kind
  values : List α

def select (xs : Collection α) (p : α → Bool) : Collection α :=
  ⟨.relation,xs.values.filter p⟩

def inputs (xs : Collection α) (filter : Option (α → Bool)) :=
  match filter with
  | none => xs
  | some p => select xs p

theorem kinds {xs : Collection α} (h : xs.kind = .proxy) :
    (inputs xs none).kind = .proxy ∧ (inputs xs (some p)).kind = .relation :=
  ⟨h,rfl⟩

theorem rows {xs : Collection α} {P : α → Prop}
    (h : ∀ x ∈ xs.values, P x) :
    ∀ y ∈ (inputs xs filter).values, P y := by
  cases filter with
  | none => exact h
  | some p => exact fun y hy => h y (List.mem_filter.mp hy).1

inductive Tx (returns : α → Prop) : Option α → Prop where
  | commit : returns x → Tx returns (some x)
  | rollback : Tx returns none

theorem upper {P R : α → Prop} (api : ∀ x, R x → P x) (tx : Tx R v) :
    ∀ y ∈ v, P y := by
  cases tx with
  | rollback => simp
  | commit h => simpa using api _ h

theorem passed {x : Option α} (ok : (x.map test).getD false = true) :
    ∃ y, x = some y ∧ test y = true := by
  cases x <;> simp_all

#print axioms kinds
#print axioms rows
#print axioms upper
#print axioms passed
end CollectionExit
