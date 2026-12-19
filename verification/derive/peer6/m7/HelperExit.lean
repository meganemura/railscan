namespace HelperExit
variable {S A V : Type}
-- Wrapper effects may change state before and after sending. Only
-- value-preserving normal forwarding is covered, not argument acceptance.
abbrev Call (S A V : Type) := String → S → A → S → V → Prop
inductive Forward (send : Call S A V) : Call S A V where
  | pass : send name before args after value → Forward send name s args t value

def Bound (send : Call S A V) (name : String) (p : V → Prop) :=
  ∀ s a t v, send name s a t v → p v

theorem helper (same : wrapper = target) (h : Bound send target p) :
    Bound (Forward send) wrapper p := by
  subst wrapper
  intro s a t v run
  cases run with
  | pass call => exact h _ _ _ _ call
#print axioms helper
end HelperExit
