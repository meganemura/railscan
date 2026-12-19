import Std
namespace Position
inductive Val where
  | none | flag (b : Bool) | integer (n : Int) | real (n : Float)
def numeric : Val → Prop
  | .integer _ | .real _ => True
  | _ => False

-- Ruby assignment returns the RHS irrespective of the setter result.
def assignGap (aggregate : Option Float) (start : Bool) : Val :=
  match aggregate with
  | none => .integer (if start then 2 - 1 else 0 + 1)
  | some x => .real (if start then x - 1 else x + 1)
theorem score : numeric (assignGap x start) := by
  cases x <;> exact trivial

def optionalBool : Val → Prop
  | .none | .flag _ => True
  | _ => False

inductive Step where
  | write (b : Bool)
  | preserve
def step (s : Val) : Step → Val
  | .write b => .flag b
  | .preserve => s

theorem sequence (xs : List Step) (h : optionalBool s) :
    optionalBool (xs.foldl step s) := by
  induction xs generalizing s with
  | nil => exact h
  | cons a xs ih =>
    apply ih
    cases a
    · exact trivial
    · exact h

theorem tail {xs : List α} {P : α → Prop} (h : ∀ a ∈ xs, P a) : ∀ a ∈ xs.tail, P a := by
  cases xs with
  | nil => simp
  | cons y ys => exact fun a ha => h a (List.mem_cons_of_mem _ ha)

inductive Lock (body : Val → Prop) : Val → Prop where
  | rollback : Lock body .none
  | commit : body v → Lock body v
theorem move (h : Lock (fun x => x = .none ∨ x = .flag true) v) :
    optionalBool v := by
  cases h with
  | rollback => trivial
  | commit h => rcases h with rfl | rfl <;> trivial

#print axioms score
#print axioms sequence
#print axioms tail
#print axioms move
end Position
