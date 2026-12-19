import Epoch
namespace Mutable.Delivery.Lifetime
open Observer

-- A retained object capability always refers to the first allocation
-- (register b). A captured frame may instead read the current a.
def run (reset pop : Bool) (pre post : List Op) :=
  [.copy true false] ++ pre ++
    (if reset then [.alloc false [.fresh true]] else []) ++ fixup pop ++ post

def protectedByRebinding (reset pop : Bool) :=
  ∀ pre post, writesB pre → writesB post → retain (run reset pop pre post) = true

theorem exact (reset pop : Bool) :
    protectedByRebinding reset pop ↔ reset = true := by
  constructor
  · intro all
    cases reset with
    | true => rfl
    | false =>
      have bad := all [] [.edit true (.push .outside)] (by simp [writesB]) (by simp [writesB])
      cases pop <;> contradiction
  · rintro rfl pre post l r
    exact isolation l r pop

theorem currentCell (xs : List Op) :
    retain (xs ++ [.edit false (.push .outside)]) = false := by
  have bad : Tag.external ∈ final (xs ++ [.edit false (.push .outside)]) := by
    simp [final,List.foldl_append,step,change,applyEdit,span,Sigfactory.ArrayGap.splice,tag]
  cases h : retain (xs ++ [.edit false (.push .outside)]) with
  | false => rfl
  | true =>
    have clean := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 _ bad
    contradiction

-- A frame read through a fresh alias suffices. Neither a saved
-- reference nor a count bound on earlier changes protects this read.
theorem captured (xs : List Op) :
    retain (xs ++ [.copy true false,.edit true (.push .outside)]) = false := by
  have bad : Tag.external ∈ final (xs ++ [.copy true false,.edit true (.push .outside)]) := by
    simp [final,List.foldl_append,step,change,Yield.Setup.applyCmd,Yield.Setup.bind,
      applyEdit,span,Sigfactory.ArrayGap.splice,tag]
  cases h : retain (xs ++ [.copy true false,.edit true (.push .outside)]) with
  | false => rfl
  | true =>
    have clean := List.all_eq_true.mp (Bool.and_eq_true_iff.mp h).2 _ bad
    contradiction

#print axioms exact
#print axioms captured
end Mutable.Delivery.Lifetime
