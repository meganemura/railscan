import ReaderPhase
namespace ReaderBypass
open ReaderPhase

structure Entry where
  allocate : Bool
  failedGuard : Bool
  failReturns : Bool

inductive Reaches (e : Entry) : Option Unit → Prop where
  | initialized : Reaches e (some ())
  | bypass : e.allocate = true → Reaches e none
  | fall : e.failedGuard = true → e.failReturns = true → Reaches e none

def nonNil (e : Entry) := !e.allocate && !(e.failedGuard && e.failReturns)

theorem exactCriterion (e : Entry) :
    nonNil e = true ↔ ∀ v, Reaches e v → fits (fun _ => True) false v := by
  constructor
  · intro ok v h
    cases h with
    | initialized => trivial
    | bypass x => simp [nonNil,x] at ok
    | fall x y => simp [nonNil,x,y] at ok
  · intro all
    have no : ¬ Reaches e none := by
      intro h
      have bad := all none h
      simp [fits] at bad
    cases x : e.allocate
    · cases y : e.failedGuard
      · simp [nonNil,x,y]
      · cases z : e.failReturns
        · simp [nonNil,x,z]
        · exact (no (.fall y z)).elim
    · exact (no (.bypass x)).elim
#print axioms exactCriterion
end ReaderBypass

namespace ReaderBypass
open ReaderPhase
theorem optional (e : Entry) : ∀ v, Reaches e v → fits (fun _ => True) true v := by
  intro v _
  cases v <;> simp [fits]

example : nonNil ⟨false,false,true⟩ = true := rfl
example : nonNil ⟨false,true,false⟩ = true := rfl
example : nonNil ⟨true,false,false⟩ = false := rfl
example : nonNil ⟨false,true,true⟩ = false := rfl
end ReaderBypass
