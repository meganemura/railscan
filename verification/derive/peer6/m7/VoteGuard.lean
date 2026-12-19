import VoteSite
open VoteSite VoteDispatch VoteReadback StoryFinder
namespace VoteGuard

-- After a possibly effectful gone? send, re-establish the domain at
-- the guard itself. Only the subsequent interval must preserve its value.
inductive Action where | unvote | upvote | flag deriving DecidableEq, Repr
def certify (action : Action) (subheadMissing standardKinds stable : Bool) :=
  stable && match action with
    | .unvote => false
    | .upvote => subheadMissing
    | .flag => standardKinds

-- Only truthy User#can_flag? exits. Tests are evaluated on its local obj.
inductive Allowed (storyTest commentTest : Bool) : Prop
  | eligible : storyTest = true → Allowed storyTest commentTest
  | existing : storyTest = true → Allowed storyTest commentTest
  | karma : storyTest = false → commentTest = true → Allowed storyTest commentTest

structure Passed (action : Action) (sub kinds stable : Bool) (obj arg : Result) : Prop where
  up : action = .upvote → obj ≠ .missing ∧ (sub = true → obj ≠ .many)
  flag : action = .flag → ∃ st ct, Allowed st ct ∧
    (kinds = true → (st = true → obj = .story) ∧ ct = false)
  frame : stable = true → arg = obj

theorem target (ok : certify action sub kinds stable = true)
    (run : Passed action sub kinds stable obj arg) : arg = .story := by
  obtain ⟨same,h⟩ := Bool.and_eq_true _ _ |>.mp ok
  rw [run.frame same]
  cases action with
  | unvote => contradiction
  | upvote =>
    obtain ⟨present,one⟩ := run.up rfl
    have := one h
    cases obj <;> first | rfl | contradiction
  | flag =>
    obtain ⟨st,ct,allowed,tests⟩ := run.flag rfl
    obtain ⟨story,noComment⟩ := tests h
    cases allowed with
    | eligible h | existing h => exact story h
    | karma _ h => simp [noComment] at h

theorem readback {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (ok : certify action sub kinds stable = true)
    (run : Passed action sub kinds stable obj arg)
    (checked : check rows = true) (mem : row ∈ rows)
    (hit : applies row (args false .story))
    (exec : VoteDispatch.Normal w (bind (args false arg)) s v t) :
    ∃ k, spell k ∈ row.result ∧ w.has t v k := by
  rw [target ok run] at exec
  exact everyApplicable checked mem hit exec

example : Passed .unvote true true true .many .many :=
  ⟨by simp, by simp, fun _ => rfl⟩
example : Passed .flag true true false .story .many :=
  ⟨by simp, fun _ => ⟨true,false,.existing rfl,by simp⟩,by simp⟩

#print axioms readback
end VoteGuard

def main : IO Unit := do
  for sub in [false,true] do
    for kinds in [false,true] do
      for stable in [false,true] do
        let actions := [VoteGuard.Action.unvote,.upvote,.flag]
        IO.println (toString (actions.map fun a => VoteGuard.certify a sub kinds stable))
