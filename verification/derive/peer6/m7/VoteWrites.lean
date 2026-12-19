import VoteRead
open LobsterLoop VoteBatch VoteIdentity VoteRead
namespace VoteWrites

inductive Edit where
  | key | count | remove | unknown
  deriving Lean.FromJson

-- Model single pair updates and deletions, including updates via aliases.
inductive Move : V → Edit → V → Prop where
  | key : Move (.array (l ++ [.tuple [k,n]] ++ r)) .key
      (.array (l ++ [.tuple [newKey,n]] ++ r))
  | count : Move (.array (l ++ [.tuple [k,n]] ++ r)) .count
      (.array (l ++ [.tuple [k,newCount]] ++ r))
  | remove : Move (.array (l ++ [p] ++ r)) .remove (.array (l ++ r))
  | skip : Move v op v
  | unknown : Move v .unknown w

def keeps (f : Field) (op : Edit) : Bool :=
  match f,op with
  | .key,.count | .count,.key | _,.remove => true
  | _,_ => false

def Back (f : Field) (old new : V) :=
  ∀ y, Read f new y → y = .nil ∨ Read f old y

def fetch (f : Field) (k n : V) := match f with | .key => k | .count => n

theorem splitRead (r : Read f (.array xs) y) :
    y = .nil ∨ ∃ k n, V.tuple [k,n] ∈ xs ∧ y = fetch f k n := by
  cases r with
  | absent => exact .inl rfl
  | present m => exact .inr ⟨_,_,m,rfl⟩

theorem one (op : Move v e w) (ok : keeps f e = true) : Back f v w := by
  intro y read
  cases op with
  | unknown => cases f <;> contradiction
  | skip => exact .inr read
  | remove =>
    rcases splitRead read with nil | ⟨k,n,mem,rfl⟩
    · exact .inl nil
    simp only [List.mem_append] at mem
    exact .inr (.present (k:=k) (n:=n) (by simp; exact mem.imp_right Or.inr))
  | @key l r old val newKey =>
    cases f with
    | key => contradiction
    | count =>
      rcases splitRead read with nil | ⟨k,n,mem,rfl⟩
      · exact .inl nil
      simp only [List.mem_append,List.mem_singleton] at mem
      rcases mem with (left | eq) | right
      · exact .inr (.present (k:=k) (n:=y) (by simp [left]))
      · cases eq
        exact .inr (.present (k:=old) (n:=y) (by simp))
      · exact .inr (.present (k:=k) (n:=y) (by simp [right]))
  | @count l r key old newCount =>
    cases f with
    | count => contradiction
    | key =>
      rcases splitRead read with nil | ⟨k,n,mem,rfl⟩
      · exact .inl nil
      simp only [List.mem_append,List.mem_singleton] at mem
      rcases mem with (left | eq) | right
      · exact .inr (.present (k:=y) (n:=n) (by simp [left]))
      · cases eq
        exact .inr (.present (k:=y) (n:=old) (by simp))
      · exact .inr (.present (k:=y) (n:=n) (by simp [right]))

inductive Trace : V → List Edit → V → Prop where
  | endHere : Trace v [] v
  | next : Move v op w → Trace w ops z → Trace v (op::ops) z

theorem replay (t : Trace v ops w) (h : ops.all (keeps f) = true) : Back f v w := by
  induction t with
  | endHere => exact fun _ r => .inr r
  | next step _ ih =>
    simp only [List.all_cons,Bool.and_eq_true] at h
    intro y read
    exact (ih h.2 y read).elim Or.inl (one step h.1 y)

theorem safeRead (issued : emit (summary hs) (ops.all (keeps f)) f = some spec)
    (steps : Collect hs xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) v)
    (writes : Trace v ops w)
    (read : Read f w out) : fits spec out := by
  have valid : ops.all (keeps f) = true := by
    cases h : ops.all (keeps f) with
    | false => simp [emit,h] at issued
    | true => rfl
  rcases replay writes valid out read with nil | prior
  · exact .inl nil
  exact (downstream issued steps sorted loop prior).2

#print axioms safeRead
end VoteWrites

open VoteWrites
def main (args : List String) : IO Unit := do
  let batches ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List (List Edit)))
  let rows := batches.map fun ops =>
    [Cache.nullable, Cache.unknown].map fun c =>
      [Field.key, Field.count].map fun f => emit c (ops.all (keeps f)) f
  IO.println (Lean.toJson rows).compress
