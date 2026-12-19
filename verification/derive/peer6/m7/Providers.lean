import Std
namespace Providers

structure Resolution (α : Type) where
  source : List Nat
  providers : List α

def valid (p : α → Prop) (r : Resolution α) := ∀ x ∈ r.providers, p x

def resolve (key : List Nat) (old : Option (Resolution α)) (fresh : Resolution α) :=
  match old with
  | none => fresh
  | some r => if r.source == key then r else fresh

theorem cache {old : Option (Resolution α)} (prior : ∀ r ∈ old, valid p r) (built : valid p next) :
    valid p (resolve key old next) := by
  cases old with
  | none => exact built
  | some r =>
    simp only [resolve]
    split
    · exact prior r rfl
    · exact built

theorem matched (h : valid p r) (hit : r.providers.find? test = some x) :
    p x := h x (List.mem_of_find?_eq_some hit)

inductive Result (α : Type) where
  | attributes (xs : List α)
  | text (s : String)
  | missing

-- Attribute removal updates the document, not the separate array returned by each.
def scrub (xs : List α) (iframe : Bool) (css : Option String) : Result α :=
  if iframe then .attributes xs
  else match css with | none => .missing | some s => .text s

def allowed (p : α → Prop) : Result α → Prop
  | .attributes xs => ∀ a ∈ xs, p a
  | .text _ | .missing => True

theorem branches {p : α → Prop} {xs : List α} (h : ∀ a ∈ xs, p a) : allowed p (scrub xs iframe css) := by
  cases iframe <;> cases css <;> first | exact h | exact trivial

#print axioms cache
#print axioms matched
#print axioms branches
end Providers
