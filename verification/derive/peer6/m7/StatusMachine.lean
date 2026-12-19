import StatusExactCore
open GeneratedStatus StatusCaller StatusExact

namespace StatusMachine
inductive Outcome where
  | returned (status : Option Bool)
  | rollback
  | raised
  deriving DecidableEq

-- A status local is initialized to nil. A thrown rollback from the
-- protected body may be absorbed here or propagate to an outer handler.
-- A false result triggers rollback after assigning false. A non-nil
-- status is retained if a late rollback is absorbed after assignment.
def finish (absorbs late : Bool) : Outcome → Outcome
  | .raised => .raised
  | .rollback => if absorbs then .returned none else .rollback
  | .returned x =>
    if late || !x.getD false then
      if absorbs then .returned x else .rollback
    else .returned x

-- State is unconstrained. No inference of commit from a returned status.
inductive Step {S : Type} : Rule → S → Outcome → S → Prop where
  | save : Step .save s (.returned (some b)) t
  | bang : Step .bang s (.returned (some true)) t
  | test : Step .predicate s (.returned (some b)) t
  | fail : Step r s .raised t
  | interrupt : Step r s .rollback t
  | forward : Step r i o j → Step (.forward r) s o t
  | scope : Step r i o j → Step (.wrap r) s (finish absorbs late o) t

theorem localResult (h : finish a b o = .returned x) :
    o = .returned x ∨ o = .rollback ∧ x = none := by
  cases o <;> cases a <;> cases b <;> simp_all [finish]
  split at h <;> simp_all

theorem refines {S : Type} {s t : S} (h : Step r s o t) :
    ∀ x, o = .returned x → Run r x := by
  induction h with
  | save => rintro _ ⟨⟩; exact .save
  | bang => rintro _ ⟨⟩; exact .bang
  | test => rintro _ ⟨⟩; exact .compare
  | fail | interrupt => intro x h; cases h
  | forward _ ih => exact fun x eq => .send (ih x eq)
  | scope _ ih =>
    intro x eq
    rcases localResult eq with hx | ⟨_,rfl⟩
    · exact .assigned (ih x hx)
    · exact .interrupted

theorem realizes (h : Run r x) : Step r () (.returned x) () := by
  induction h with
  | save => exact .save
  | bang => exact .bang
  | compare => exact .test
  | assigned _ ih =>
    have h := Step.scope (s := ()) (t := ()) (absorbs := true) (late := true) ih
    simpa [finish] using h
  | interrupted => exact .scope (i := ()) (j := ()) (absorbs := true) (late := false) .interrupt
  | send _ ih => exact .forward ih

theorem arm {S : Type} {s t : S} (ok : check c = true) (mem : ty ∈ c.returns)
    (trace : Step c.rule s (.returned x) t) : denotes ty x :=
  (exactArm ok mem).mp (refines trace x rfl)

theorem sharp (ok : check c = true) (mem : ty ∈ c.returns) (allowed : denotes ty x) :
    Step c.rule () (.returned x) () :=
  realizes ((exactArm ok mem).mpr allowed)

example : finish true false (.returned (some false)) = .returned (some false) := rfl
example : finish true false (finish false false (.returned (some false))) = .returned none := rfl
example : finish true true (.returned (some true)) = .returned (some true) := rfl
example : finish true false .raised = .raised := rfl
#print axioms arm
#print axioms sharp
end StatusMachine
