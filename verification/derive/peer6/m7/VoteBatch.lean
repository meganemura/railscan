import VoteState
open LobsterLoop VoteState
namespace VoteBatch
abbrev Hist := List Event

def join : Cache → Cache → Cache
  | .unknown, _ | _, .unknown => .unknown
  | .nullable, _ | _, .nullable => .nullable
  | _, _ => .clean

def boundFor (h : Hist) := h.foldl transfer .unknown

def summary : List Hist → Cache
  | [] => .clean
  | h :: hs => join (boundFor h) (summary hs)

theorem unionReader : Reader (join a b) k ↔ Reader a k ∨ Reader b k := by
  cases a <;> cases b <;> simp [join] <;>
    first | exact fun _ => .unbounded
          | intro h; cases h with
            | stored => exact .stored
            | dirty h => simp at h

theorem covered (m : h ∈ hs) (p : Path input h k) : Reader (summary hs) k := by
  induction hs with
  | nil => simp at m
  | cons x xs ih =>
    rw [summary,unionReader]
    rcases List.mem_cons.mp m with rfl | tail
    · exact .inl (replay .unbounded p)
    · exact .inr (ih tail)

theorem predecessor (h : Reader (transfer c e) w) :
    ∃ v, Reader c v ∧ Change v e w := by
  cases e with
  | reload =>
    simp only [transfer] at h
    cases h with
    | stored => exact ⟨.text,.stored,.fresh⟩
    | dirty impossible => simp at impossible
  | saveOther => exact ⟨_,h,.old⟩
  | opaqueWrite => exact ⟨.text,.stored,.arbitrary⟩
  | dirty =>
    cases c with
    | unknown => exact ⟨_,.unbounded,.keep⟩
    | clean | nullable =>
      simp only [transfer] at h
      cases h with
      | stored => exact ⟨.text,.stored,.keep⟩
      | dirty => exact ⟨.text,.stored,.edit⟩

theorem realize (h : Reader (es.foldl transfer c) w) :
    ∃ v, Reader c v ∧ Path v es w := by
  induction es generalizing c with
  | nil => exact ⟨w,h,.empty⟩
  | cons e es ih =>
    obtain ⟨u,r,p⟩ := ih (c := transfer c e) h
    obtain ⟨v,old,change⟩ := predecessor r
    exact ⟨v,old,.next change p⟩

theorem exactBatch (nonempty : hs ≠ []) :
    Reader (summary hs) k ↔ ∃ h ∈ hs, ∃ initial, Path initial h k := by
  constructor
  · induction hs with
    | nil => contradiction
    | cons h hs ih =>
      intro r
      rw [summary,unionReader] at r
      rcases r with cur | rest
      · obtain ⟨v,_,p⟩ := realize (es := h) (c := .unknown) cur
        exact ⟨h,by simp,v,p⟩
      · by_cases empty : hs = []
        · subst hs
          simp only [summary] at rest
          cases rest with
          | stored =>
            obtain ⟨v,_,p⟩ := realize (es := h) (c := .unknown) (w := .text) .stored
            exact ⟨h,by simp,v,p⟩
          | dirty bad => simp at bad
        · obtain ⟨x,m,p⟩ := ih empty rest
          exact ⟨x,by simp [m],p⟩
  · rintro ⟨_,m,_,p⟩
    exact covered m p
#print axioms exactBatch
inductive Tally (hs : List Hist) : List (V × Nat) → Prop where
  | start : Tally hs []
  | add : Tally hs xs → h ∈ hs → Path initial h k → Tally hs ((k,1)::xs)
  | hit : Tally hs (xs ++ [(k,n)] ++ ys) → h ∈ hs → Path initial h k →
      Tally hs (xs ++ [(k,n+1)] ++ ys)

theorem accumulated (run : Tally hs xs) : Accumulate (summary hs) xs := by
  induction run with
  | start => exact .start
  | add _ m p ih => exact .add ih (covered m p)
  | hit _ _ _ ih => exact .hit ih

theorem result (h : voteType (summary hs) = some ty) (run : Tally hs xs)
    (sorted : List.Perm ys xs)
    (loop : Loop (votes (keyBound (summary hs))) (.array (ys.map pair)) out) :
    (ty = "(::Array[[::String, ::Integer]] | nil)" ∧
      (votes (fun x => x = .text) out ∨ out = .nil)) ∨
    (ty = "(::Array[[::String?, ::Integer]] | nil)" ∧
      (votes (fun x => x = .text ∨ x = .nil) out ∨ out = .nil)) :=
  projected h (accumulated run) sorted loop
#print axioms result
end VoteBatch

open VoteBatch
structure Inventory where
  required : List Nat
  supplied : List (Nat × Hist)
  deriving Lean.FromJson

def selectVote (i : Inventory) :=
  let keys := i.supplied.map Prod.fst
  if !i.required.isEmpty && keys == i.required && keys.eraseDups == keys then
    voteType (summary (i.supplied.map Prod.snd))
  else none

theorem completeInputs (ok : selectVote i = some ty) :
    i.required ≠ [] ∧ i.supplied.map Prod.fst = i.required := by
  simp only [selectVote] at ok
  split at ok
  next h =>
    simp at h
    exact h.1
  next => contradiction

#print axioms completeInputs
def main (args : List String) : IO Unit := do
  let cases ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Inventory))
  IO.println (Lean.toJson (cases.map selectVote)).compress
