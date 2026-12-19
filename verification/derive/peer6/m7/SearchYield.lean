import SearchExit
namespace SearchYield
open SearchExit RelationPath
variable {S : Type} {send : Send S Result} {q : S → Result}

inductive Mode where
  | stories | comments
  deriving DecidableEq
def selected : Mode → Model
  | .stories => .story
  | .comments => .comment

-- The result type alone loses emptiness; carry it as an independent fact.
inductive Batch where
  | empty (model : Model)
  | comments (ids : List Nat)
  | topics (ids : List Nat)

def shape : Batch → Result
  | .empty m => .rel .plain m
  | .comments _ => .rel .plain .comment
  | .topics _ => .array .topic

inductive Fill (send : Send S Result) (q : S → Result) : Mode → Batch → Prop where
  | empty : Fill send q mode (.empty (selected mode))
  | topics : Path send tailCalls s (.rel .plain .topic) t v →
      Fill send q .stories (.topics ids)
  | comments : q s = .rel .plain .comment → send "limit!" s (q s) t x →
      send "offset!" t (q t) u y → Fill send q .comments (.comments ids)

theorem refines (api : Contracts send) (bang : Bang send q) (h : Fill send q mode b) : Exit send q .perform (shape b) := by
  cases h with
  | empty => exact .blank (by cases mode <;> simp [selected])
  | topics p =>
    have h := Exit.story (q := q) p
    rw [storyEnd api p] at h
    exact .call (.inl rfl) h
  | comments start lim off =>
    have h := Exit.comment start lim off
    rw [commentEnd bang start lim off] at h
    exact .call (.inr rfl) h

inductive Cache (send : Send S Result) (q : S → Result) (mode : Mode) : Option Batch → Prop where
  | init : Cache send q mode none
  | replace : Cache send q mode old → Cache send q mode (some (.empty (selected mode)))
  | compute : Cache send q mode none → Fill send q mode b → Cache send q mode (some b)
  | reuse : Cache send q mode (some b) → Cache send q mode (some b)

theorem origin (h : Cache send q mode (some b)) : Fill send q mode b := by
  generalize eq : some b = state at h
  induction h with
  | init => contradiction
  | replace _ _ => cases eq; exact .empty
  | compute _ r _ => cases eq; exact r
  | reuse _ ih => exact ih eq

inductive Yield : Batch → Model → Nat → Prop where
  | comment : i ∈ ids → Yield (.comments ids) .comment i
  | topic : i ∈ ids → Yield (.topics ids) .topic i

theorem each (past : Cache send q mode (some b)) (y : Yield b m id') :
    m = (match mode with | .stories => .topic | .comments => .comment) := by
  cases origin past <;> cases y <;> rfl

theorem controller (api : Contracts send) (bang : Bang send q)
    (past : Cache send q .stories (some b)) (ok : emit f .results = some ts) :
    rbs (shape b) ∈ ts ∧ ∀ m i, Yield b m i → m = .topic :=
  ⟨permits api bang (.miss (refines api bang (origin past))) ok, fun _ _ h => each past h⟩

example : shape (.empty .comment) = shape (.comments [1]) ∧
    (∀ m i, ¬ Yield (.empty .comment) m i) ∧ Yield (.comments [1]) .comment 1 :=
  ⟨rfl,(fun _ _ h => by cases h),.comment (by simp)⟩
#print axioms controller
end SearchYield

namespace SearchYield
open SearchExit RelationPath
inductive Value where
  | record (model : Model) (identity : Nat)
  | number (n : Int)
  | nil

def topic : Value → Prop
  | .record .topic _ => True
  | _ => False

def integer : Value → Prop
  | .number _ => True
  | _ => False

def supplied (b : Batch) : Value → Prop
  | .record m i => Yield b m i
  | _ => False

theorem mappedIds {send : Send S Result} {q : S → Result} {get : Send T Value}
    (past : Cache send q .stories (some b))
    (enumerate : ∀ x ∈ xs, supplied b x)
    (pk : Edge get "headline_id" topic integer)
    (run : Collect get "headline_id" xs s ys t) : ∀ y ∈ ys, integer y := by
  apply mapped pk run
  intro x mem
  have h := enumerate x mem
  cases x with
  | nil | number => contradiction
  | record m i =>
    have eq : m = .topic := each past (show Yield b m i from h)
    subst m
    trivial

example : Yield (.comments [0]) .comment 0 ∧ ¬ topic (.record .comment 0) :=
  ⟨.comment (by simp),by simp [topic]⟩
#print axioms mappedIds
end SearchYield
