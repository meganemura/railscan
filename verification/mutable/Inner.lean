import Recovery
import Revisit
namespace Mutable.Inner
open Observer

-- Unknown dispatch is deliberately not represented by an empty set.
-- A complete set is an independent obligation of the lexical resolver.
inductive Lookup where
  | standard
  | ignoreReset
  | yieldForeign
  deriving DecidableEq

def observe (lookup : Lookup) (a : List Tag) :=
  match lookup with
  | .standard => applyEdit a (.replace [.fresh true])
  | .ignoreReset => a
  | .yieldForeign => [.external]

def permits (closed : Bool) (candidates : List Lookup) (a : List Tag) :=
  closed && !candidates.isEmpty &&
    candidates.all fun l => eligible (observe l a)

theorem guarded {closed candidates a} (yes : permits closed candidates a = true)
    {l} (member : l ∈ candidates) :
    closed = true ∧ observe l a ≠ [] ∧ ∀ x ∈ observe l a, x = .token := by
  obtain ⟨head,all⟩ := Bool.and_eq_true_iff.mp yes
  have good := List.all_eq_true.mp all l member
  simp [eligible,List.all_eq_true] at good
  exact ⟨(Bool.and_eq_true_iff.mp head).1,good⟩

-- Even when the reset is uncertain, an already clean receiver can
-- survive both effect alternatives. Uncertainty about each is separate.
theorem unchangedOrReset (a : List Tag) :
    permits true [.standard,.ignoreReset] a = eligible a := by
  simp [permits,eligible,observe,applyEdit,span,Sigfactory.ArrayGap.splice,tag]

theorem mayReplaceRead {candidates} (h : Lookup.yieldForeign ∈ candidates)
    (a : List Tag) : permits true candidates a = false := by
  cases answer : permits true candidates a with
  | false => rfl
  | true =>
    have wrong := (guarded answer h).2.2 .external (by simp [observe])
    contradiction

#print axioms guarded
#print axioms unchangedOrReset
end Mutable.Inner
