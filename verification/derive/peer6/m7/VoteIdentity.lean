import VoteBatch
open VoteBatch VoteState LobsterLoop
namespace VoteIdentity

-- Tokens follow object identity within one trace, never database ids.
structure State where
  live : List Nat
  history : Nat → Hist

def State.drop (s : State) (key : Nat) :=
  { s with live := s.live.filter (· != key) }

def State.touch (s : State) (key : Nat) (e : Event) :=
  { s with history := fun i => if i == key then s.history i ++ [e] else s.history i }

def State.paths (s : State) := s.live.map s.history

def Valid (s : State) (heap : Nat → V) :=
  ∀ i ∈ s.live, ∃ start, Path start (s.history i) (heap i)

theorem dropValid (valid : Valid s heap) : Valid (s.drop k) heap := by
  intro i mem
  exact valid i (List.mem_filter.mp mem).1

theorem extend (p : Path start h old) (step : Change old e v) :
    Path start (h ++ [e]) v := by
  induction p with
  | empty => exact .next step .empty
  | next move _ ih => exact .next move (ih step)

theorem touchValid (valid : Valid s heap) (step : Change (heap k) e v) :
    Valid (s.touch k e) (fun i => if i == k then v else heap i) := by
  intro i mem
  obtain ⟨z,p⟩ := valid i mem
  refine ⟨z,?_⟩
  by_cases eq : i = k
  · subst i
    simpa [State.touch] using extend p step
  · simpa [State.touch,eq] using p

theorem stale {s : State} (missing : k ∉ s.live) : (s.touch k e).paths = s.paths := by
  apply List.map_congr_left
  intro i mem
  have ne : i ≠ k := by rintro rfl; exact missing mem
  simp [State.touch,ne]

theorem survivor (valid : Valid s heap) (member : i ∈ s.live) (ne : i ≠ k) :
    Reader (summary (s.drop k).paths) (heap i) := by
  obtain ⟨_,p⟩ := valid i member
  exact covered (List.mem_map.mpr ⟨i,List.mem_filter.mpr ⟨member,by simp [ne]⟩,rfl⟩) p

theorem cleanAfterDrop (valid : Valid s heap)
    (clean : summary (s.drop k).paths = .clean)
    (member : i ∈ s.live) (ne : i ≠ k) : heap i = .text := by
  have h := survivor valid member ne
  rw [clean] at h
  exact readerBound h

#print axioms cleanAfterDrop
#print axioms stale
#print axioms touchValid
theorem reloadValid (fresh : heap k = V.text) :
    Valid ⟨[k],fun _ => [.reload]⟩ heap := by
  intro i h
  have eq : i = k := List.mem_singleton.mp h
  subst i
  rw [fresh]
  exact ⟨.text,.next .fresh .empty⟩

theorem exactLive (valid : Valid s heap) (clean : summary s.paths = .clean)
    (live : i ∈ s.live) : heap i = .text := by
  obtain ⟨v,p⟩ := valid i live
  have h : Reader (summary s.paths) (heap i) :=
    covered (List.mem_map.mpr ⟨i,live,rfl⟩) p
  rw [clean] at h
  exact readerBound h

-- One snapshot per yielded key, so membership may vary between visits.
structure Visit (hs : List Hist) (key : V) where
  state : State
  heap : Nat → V
  token : Nat
  valid : Valid state heap
  member : token ∈ state.live
  read : heap token = key
  listed : state.history token ∈ hs

inductive Collect (hs : List Hist) : List (V × Nat) → Prop where
  | start : Collect hs []
  | add : Collect hs xs → Visit hs k → Collect hs ((k,1)::xs)
  | hit : Collect hs (xs ++ [(k,n)] ++ ys) → Visit hs k →
      Collect hs (xs ++ [(k,n+1)] ++ ys)

theorem pathFor (r : Visit hs k) : ∃ v, Path v (r.state.history r.token) k := by
  obtain ⟨v,p⟩ := r.valid r.token r.member
  rw [r.read] at p
  exact ⟨v,p⟩

theorem rollup (steps : Collect hs xs) : Tally hs xs := by
  induction steps with
  | start => exact .start
  | add _ r ih =>
    obtain ⟨_,p⟩ := pathFor r
    exact .add ih r.listed p
  | hit _ r ih =>
    obtain ⟨_,p⟩ := pathFor r
    exact .hit ih r.listed p
#print axioms rollup
end VoteIdentity

open VoteIdentity
structure Evidence where
  action : String
  key : Nat
  live : List Nat
  nullable : Bool
  deriving Lean.FromJson, Inhabited

def update (s : State) (r : Evidence) : Option State :=
  match r.action with
  | "drop" => if s.live.contains r.key then some (s.drop r.key) else none
  | "replace" => if s.live.contains r.key then none else some ⟨[r.key],fun _ => [.reload]⟩
  | "dirty" => some (s.touch r.key .dirty)
  | _ => none

def acceptsTrace (events : List Evidence) : Bool := Id.run do
  let mut s : State := ⟨[0,1,2],fun i => if i == 0 then [.reload] else [.reload,.dirty]⟩
  for e in events do
    let some next := update s e | return false
    if next.live != e.live then return false
    s := next
    let t := voteType (summary s.paths)
    if t.isNone || (t == voteType .clean) == e.nullable then return false
  return true

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Evidence))
  unless rows.length == 5 && acceptsTrace rows do throw (IO.userError "trace")
  for (r,i) in rows.zipIdx do
    if acceptsTrace (rows.set i {r with nullable := !r.nullable}) ||
        acceptsTrace (rows.set i {r with live := []}) then throw (IO.userError "mutation")
  if acceptsTrace (rows.set 3 {rows[3]! with key := 3}) then throw (IO.userError "alias")
  IO.println "5 checkpoints, 11 rejected mutations"
