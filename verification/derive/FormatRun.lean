import FormatExit
namespace FormatExit
-- An abstract request may leave via a nonlocal return, select a handler,
-- or raise before producing a value. Index validity is part of normal runs.
inductive Request where
| escape (site : Nat)
| select (handler branch : Nat)
| failed

def run (p : Plan) : Request → Option Leaf
| .failed => none
| .escape i => p.early[i]?
| .select i j => do
  let branches ← p.handlers[i]?
  branches[j]?

theorem normal {p : Plan} {q x} (h : run p q = some x) : Returns p x := by
  cases q with
  | failed => contradiction
  | escape i => exact .early (List.mem_of_getElem? h)
  | select i j =>
    unfold run at h
    cases hi : p.handlers[i]? with
    | none => simp [hi] at h
    | some xs =>
      simp [hi] at h
      exact .selected (List.mem_of_getElem? hi) (List.mem_of_getElem? h)

-- Pointwise equality, not just an identical union: distinct registrations
-- returning the same type are still independently required.
def agrees (p cert : Plan) : Bool :=
  p.early == cert.early && p.handlers == cert.handlers

theorem checked {V : Type} {fits : V → String → Prop} {v : V} {p cert q x}
    (same : agrees p cert = true)
    (h : run p q = some x) (api : fits v (label x)) :
    ∃ s ∈ types cert, fits v s := by
  have eq : p = cert := by
    cases p; cases cert; simp [agrees] at same; simp [same]
  subst cert
  exact sound (normal h) api

example : types ⟨[],[[.render],[.render]]⟩ = types ⟨[],[[.render]]⟩ ∧
    agrees ⟨[],[[.render],[.render]]⟩ ⟨[],[[.render]]⟩ = false := by decide
end FormatExit
#print axioms FormatExit.checked
