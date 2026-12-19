import YieldReturn
open Body YieldReturn
namespace TailYield

-- The ordinary callback bound covers next. A break returning from the outer
-- method requires its own bound and is deliberately absent from this rule.
def Contract (go : Expr → M V) (name : String) (b : Expr) (s : State)
    (arg result : V → Prop) :=
  ∀ x, arg x → ∀ v t,
    (go b).run (enter s name x) = (.ok v,t) ∨
    (go b).run (enter s name x) = (.error (.next v),t) → result v

theorem preserves {A R : V → Prop}
    (typed : Contract go name b s A R) (input : A x)
    (cb : (yieldOne go name x b).run s = (.ok (.ok v),t)) : R v := by
  obtain ⟨u,h⟩ := origins cb
  exact typed x input v u h

def identityOf (arg result : String) := arg == result && result == "R"

theorem linked (same : identityOf a b = true) (env : String → V → Prop)
    (typed : Contract go name body s A (env a)) (input : A x)
    (cb : (yieldOne go name x body).run s = (.ok (.ok v),t)) : env b v := by
  have eq := (beq_iff_eq.mp (Bool.and_eq_true _ _ |>.mp same).1)
  rw [← eq]
  exact preserves typed input cb

#print axioms linked
end TailYield
