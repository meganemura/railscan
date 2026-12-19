import Std
namespace Registration

inductive Input where
  | missing
  | array (xs : List (Option String))
  | scalar (s : String)
  | other

def accepts : Input → Bool
  | .missing => true
  | .array xs => xs.all Option.isSome
  | _ => false

-- Only the two accepted alternatives are used. Arbitrary conversion on
-- other objects is deliberately unconstrained.
def convert (fallback : Input → List (Option String)) (x : Input) :=
  match x with
  | .missing => []
  | .array xs => xs
  | _ => fallback x

theorem strings (h : accepts input = true) :
    ∀ x ∈ convert f input, ∃ s, x = some s := by
  cases input with
  | array xs =>
    intro x hx
    have m := List.all_eq_true.mp h x hx
    cases x <;> simp_all
  | _ => simp_all [accepts,convert]

-- Ruby any? does not detect a residual nil. The first guard is essential.
def bad (x : Option String) := x.isSome && x != some "code"

theorem codes (h : accepts input = true)
    (good : (convert f input).any bad = false) :
    ∀ x ∈ convert f input, x = some "code" := by
  intro x hx
  obtain ⟨s,rfl⟩ := strings h x hx
  have e := List.any_eq_false.mp good _ hx
  simpa [bad] using e

example : [none].any bad = false := rfl
example : accepts (.array [none]) = false := rfl
example : accepts (.array [some "code",some "code"]) = true := rfl

inductive Register (f : Input → List (Option String)) (x : Input)
    (create : α → Prop) : α → Prop where
  | normal : accepts x = true → (convert f x).any bad = false →
    create v → Register f x create v

theorem result {P : α → Prop} {create : α → Prop} (api : ∀ v, create v → P v)
    (ok : Register f x create v) : P v ∧ ∀ i ∈ convert f x, i = some "code" := by
  cases ok with
  | normal h good value => exact ⟨api _ value, codes h good⟩
#print axioms result
end Registration
