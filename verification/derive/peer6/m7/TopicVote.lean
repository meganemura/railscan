import SearchYield
import AttributeReader
import PathSemantics

namespace TopicVote
open AttributeReader
structure Row where
  storyId : Int
  vote : Int
  reason : String

-- Reuse the key-indexed fold. Here the key is story_id, never comment_id.
def keyed (r : Row) : PathSemantics.VoteRow := ⟨some r.storyId,r.vote,r.reason⟩
def lookup (id : Int) (rows : List Row) :=
  (rows.map keyed).foldl PathSemantics.assign (fun _ => .nil) (some id)

def unpack : PathSemantics.Value → Option (Value × Value)
  | .nil => some (.nil,.nil)
  | .reasoned n s => some (.number n,.text s)
  | _ => none

def score : Field := ⟨"::Topic","current_vote",.integer,false⟩
def reason : Field := ⟨"::Topic","current_vote_reason",.string,false⟩

theorem both (rows : List Row) (id : Int) :
    ∃ a b, unpack (lookup id rows) = some (a,b) ∧
      Write score a a a ∧ Write reason b b b := by
  unfold lookup
  rw [PathSemantics.lastWrite]
  split
  · exact ⟨.nil,.nil,rfl,.normal .missing,.normal .missing⟩
  · next row _ => exact ⟨.number row.score,.text row.reason,rfl,.normal .int,.normal .str⟩

def Safe (f : Field) (old next : Value) (log : List Value) :=
  History f (old :: log) next ∧ tag next ∈ [base f.kind,"nil"] ∧
  signature (tag next) ∈ domain.map signature

theorem safe (prior : History f log old) (write : Write f x x x)
    (available : emit f true true = some [base f.kind,"nil"]) : Safe f old x log := by
  obtain ⟨_,_,a,b,c⟩ := written available prior write
  exact ⟨b,c,a⟩

theorem controller {send : RelationPath.Send S SearchExit.Result} {q : S → SearchExit.Result}
    (cache : SearchYield.Cache send q .stories (some batch))
    (item : SearchYield.Yield batch m index)
    (prev : History score xs old) (other : History reason ys why)
    (rows : List Row) (id : Int) :
    m = .topic ∧ ∃ a b, unpack (lookup id rows) = some (a,b) ∧
      Safe score old a xs ∧ Safe reason why b ys := by
  obtain ⟨a,b,eq,v,r⟩ := both rows id
  exact ⟨SearchYield.each cache item,a,b,eq,safe prev v rfl,safe other r rfl⟩

example : unpack (lookup 1 []) = some (.nil,.nil) := by decide
example : unpack (lookup 1 [⟨1,1,"a"⟩,⟨1,-1,"b"⟩]) = some (.number (-1),.text "b") := by decide
#print axioms controller
end TopicVote
