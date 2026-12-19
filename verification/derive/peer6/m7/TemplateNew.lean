import Lean.Data.Json
open Lean
namespace TemplateNew

structure Contract where
  init : List String
  ctor : List String
  deriving FromJson

def check (r : Contract) :=
  r.init == ["(::ActionView::Base context) -> void"] &&
  r.ctor == ["(::ActionView::Base context) -> ::JbuilderTemplate"]

inductive Local where
  | absent
  | nilV
  | falseV
  | truthy (id : Nat)

def fallback : Local → Bool
  | .truthy _ => false
  | _ => true

structure Builder where
  id : Nat
  context : Nat

-- Each run records whether the RHS of ||= ran. Truthy locals are opaque.
inductive Run (view : Nat) : Local → Option Builder → Nat → Prop
  | skip : Run view (.truthy n) none n
  | alloc (h : fallback localVal = true) :
      Run view localVal (some ⟨fresh,view⟩) fresh

theorem result (ok : check r = true) (ev : Run v l created n) :
    (created = none ∧ l = .truthy n) ∨
    (fallback l = true ∧ created = some ⟨n,v⟩ ∧
      r.init = ["(::ActionView::Base context) -> void"] ∧
      r.ctor = ["(::ActionView::Base context) -> ::JbuilderTemplate"]) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  cases ev with
  | skip => exact .inl ⟨rfl,rfl⟩
  | alloc h => exact .inr ⟨h,rfl,ok⟩

example : Run 0 (.truthy 1) none 1 := .skip
example : Run 0 .falseV (some ⟨1,0⟩) 1 := .alloc rfl
#print axioms result
end TemplateNew

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List TemplateNew.Contract)
    | throw (IO.userError "bad contracts")
  IO.println (toJson (rows.map TemplateNew.check)).compress
