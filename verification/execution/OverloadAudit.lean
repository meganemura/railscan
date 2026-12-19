namespace OverloadAudit

variable {T : Type}
def Agree (reachable : T → Prop) := ∀ x y, reachable x → reachable y → x = y

-- Reachability is an over-approximation of the actual implementation,
-- including extensions inherited from other declarations.
theorem exactChoice {reachable : T → Prop} {selected actual : T}
    (agree : Agree reachable) (candidate : reachable selected)
    (covers : reachable actual) : selected = actual :=
  agree selected actual candidate covers

inductive Tag where | decimal | integer
def localOnly (x : Tag) := x = .decimal

theorem incomplete : Agree localOnly ∧ ¬localOnly .integer ∧
    ¬Agree (fun _ : Tag => True) := by
  refine ⟨fun _ _ a b => Eq.trans a b.symm, ?_, ?_⟩
  · intro eq; cases eq
  · intro agree
    have eq := agree .decimal .integer trivial trivial
    cases eq

#print axioms exactChoice
#print axioms incomplete
end OverloadAudit
