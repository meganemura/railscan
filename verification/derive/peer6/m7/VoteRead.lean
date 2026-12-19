import VoteIdentity
open LobsterLoop VoteBatch VoteIdentity
namespace VoteRead

inductive Field where
  | key | count

def column (f : Field) (key : V) :=
  match f with
  | .key => key
  | .count => V.number

-- A normal safe-navigation read on an unchanged array of pairs.
inductive Read (f : Field) : V → V → Prop where
  | bypass : Read f .nil .nil
  | absent : Read f (.array []) .nil
  | present : V.tuple [k,n] ∈ xs → Read f (.array xs) (match f with | .key => k | .count => n)

theorem fieldBound (pre : votes P v ∨ v = .nil)
    (read : Read f v answer) :
    answer = .nil ∨ ∃ k, P k ∧ answer = column f k := by
  cases read with
  | bypass | absent => exact .inl rfl
  | present mem =>
    rcases pre with valid | bad
    · obtain ⟨_,eq,w,pk,rfl⟩ := valid _ mem
      cases eq
      exact .inr ⟨_,pk,by cases f <;> rfl⟩
    · contradiction

def ty : Field → String
  | .key => "::String?"
  | .count => "::Integer?"

def fits (spec : String) (v : V) :=
  v = .nil ∨ (spec = "::String?" ∧ v = .text) ∨ (spec = "::Integer?" ∧ v = .number)

theorem fieldResult (pre : votes P v ∨ v = .nil)
    (boundKey : ∀ k, P k → k = .text ∨ k = .nil)
    (read : Read f v answer) : fits (ty f) answer := by
  rcases fieldBound pre read with rfl | ⟨k,pk,rfl⟩
  · exact .inl rfl
  cases f with
  | count => exact .inr (.inr ⟨rfl,rfl⟩)
  | key =>
    rcases boundKey k pk with rfl | rfl
    · exact .inr (.inl ⟨rfl,rfl⟩)
    · exact .inl rfl

theorem composed (issued : voteType (summary hs) = some spec)
    (steps : Collect hs xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) v)
    (read : Read f v out) : fits (ty f) out := by
  rcases VoteBatch.result issued (rollup steps) sorted loop with ⟨_,r⟩ | ⟨_,r⟩
  · exact fieldResult r (fun _ h => Or.inl h) read
  · exact fieldResult r (fun _ h => h) read

#print axioms composed
end VoteRead

namespace VoteRead
-- Losing all key information need not lose the count. This proof has no
-- voteType premise and does not require rendering an intermediate RBS.
theorem countOnly (steps : Collect hs xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) v)
    (read : Read .count v out) : fits (ty .count) out := by
  have pre := voteReturn (counts (accumulated (rollup steps))) sorted loop
  rcases fieldBound pre read with rfl | ⟨_,_,rfl⟩
  · exact .inl rfl
  · exact .inr (.inr ⟨rfl,rfl⟩)

def emit (c : Cache) (stable : Bool) (f : Field) : Option String :=
  if stable then match f with
    | .key => (voteType c).map fun _ => ty .key
    | .count => some (ty .count)
  else none

theorem downstream (issued : emit (summary hs) stable f = some spec)
    (steps : Collect hs xs) (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) v)
    (read : Read f v out) : stable = true ∧ fits spec out := by
  cases stable <;> simp [emit] at issued
  refine ⟨rfl,?_⟩
  cases f with
  | count =>
    simp at issued
    subst spec
    exact countOnly steps sorted loop read
  | key =>
    cases eq : voteType (summary hs) <;> simp [eq] at issued
    subst spec
    exact composed eq steps sorted loop read

#print axioms downstream
end VoteRead
open VoteRead
def main (args : List String) : IO Unit := do
  for (stem,c,stable) in [("known",Cache.clean,true),("maybe",.nullable,true),
      ("unbounded",.unknown,true),("changed",.clean,false)] do
    let mut body := "class ::HistogramConsumer\n"
    for (name,f) in [("last_title",Field.key),("last_count",.count)] do
      if let some t := emit c stable f then
        body := body ++ s!"  def {name}: () -> {t}\n"
    IO.FS.writeFile (args.head! ++ "/" ++ stem ++ ".rbs") (body ++ "end\n")
