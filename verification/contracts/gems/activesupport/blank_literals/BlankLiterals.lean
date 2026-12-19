namespace Sigfactory.BlankLiterals

-- Closed expressions. The stopping value is false for && and true for ||.
inductive Expr where
  | lit (v : Bool)
  | short (stop : Bool) (left right : Expr)

inductive Runs : Expr → Bool → Prop where
  | lit : Runs (.lit v) v
  | skip : Runs l s → Runs (.short s l r) s
  | next : Runs l (!s) → Runs r v → Runs (.short s l r) v

def infer : Expr → Bool
  | .lit v => v
  | .short s l r => if infer l == s then s else infer r

theorem unique {e : Expr} {v : Bool} (h : Runs e v) : infer e = v := by
  induction h with
  | lit => rfl
  | @skip _ s _ _ ih => rw [infer, ih]; cases s <;> rfl
  | @next _ s _ _ _ _ hl hr => rw [infer, hl, hr]; cases s <;> rfl

theorem total (e : Expr) : Runs e (infer e) := by
  induction e with
  | lit => exact .lit
  | short s l r hl hr =>
    rw [infer]
    generalize infer l = v at hl ⊢
    cases s <;> cases v
    · exact .skip hl
    · exact .next hl hr
    · exact .next hl hr
    · exact .skip hl

def accepts (e : Expr) (claimed : Bool) : Bool := infer e == claimed

theorem exact_type (e : Expr) (claimed : Bool) (h : accepts e claimed = true) :
    ∀ v, Runs e v ↔ v = claimed := by
  have eq : infer e = claimed := by
    unfold accepts at h
    generalize infer e = v at h ⊢
    cases v <;> cases claimed <;> first | rfl | contradiction
  subst claimed
  exact fun v => ⟨fun run => (unique run).symm, fun hv => hv.symm ▸ total e⟩

end Sigfactory.BlankLiterals
