import Std
namespace Renderer

inductive Cell where
  | direct (id : Nat)
  | factory (make : Unit → Nat)
  | foreign

def good : Cell → Prop
  | .foreign => False
  | _ => True

def resolve : Cell → Option Nat
  | .direct id => some id
  | .factory make => some (make ())
  | .foreign => none

def lastWrite (initial : Cell) (writes : List Cell) :=
  writes.foldl (fun _ v => v) initial

theorem ready (init : good initial) (valid : ∀ v ∈ writes, good v) :
    ∃ id, resolve (lastWrite initial writes) = some id := by
  induction writes generalizing initial with
  | nil => cases initial <;> simp_all [good,resolve,lastWrite]
  | cons a xs ih =>
    exact ih (initial:=a) (valid _ (by simp)) (fun v h => valid v (by simp [h]))

example : resolve (lastWrite (.direct 0) [.foreign]) = none := rfl

theorem reader {P : α → Prop} (old : ∀ x, prior = some x → P x)
    (fresh : P built) : P (prior.getD built) := by
  cases prior with
  | none => exact fresh
  | some v => exact old v rfl

#print axioms ready
#print axioms reader
end Renderer
