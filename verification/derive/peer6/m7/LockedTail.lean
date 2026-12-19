import TailYield
open Body TailYield
namespace LockedTail

-- A zero-parameter block ignores the modeled argument. The Ruby call
-- convention and the may-rollback flag remain public API premises.
inductive Normal (mayRollback : Bool) (go : Expr → M V) (name : String)
    (x : V) (b : Expr) (s : State) : V → Prop where
  | pass : (yieldOne go name x b).run s = (.ok (.ok v),t) →
      Normal mayRollback go name x b s v
  | rollback : mayRollback = true → Normal mayRollback go name x b s .null

def permits (nullable : Bool) (P : V → Prop) (v : V) :=
  P v ∨ nullable = true ∧ v = .null

theorem forwarded (same : identityOf a r = true) (env : String → V → Prop)
    (typed : Contract go name b s A (env a)) (input : A x)
    (exit : Normal rollback go name x b s v) :
    permits rollback (env r) v := by
  cases exit with
  | pass cb => exact Or.inl (linked same env typed input cb)
  | rollback h => exact Or.inr ⟨h,rfl⟩

example : ¬ permits false (fun v => v = .bool true) .null := by simp [permits]

def accepts (rollback nullable : Bool) (a r : String) :=
  rollback == nullable && identityOf a r

theorem checked (check : accepts rollback nullable a r = true)
    (env : String → V → Prop)
    (typed : Contract go name b s A (env a)) (input : A x)
    (exit : Normal rollback go name x b s v) :
    permits nullable (env r) v := by
  simp only [accepts,Bool.and_eq_true,beq_iff_eq] at check
  rw [← check.1]
  exact forwarded check.2 env typed input exit

#print axioms checked
end LockedTail
