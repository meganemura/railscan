import CacheNested
namespace CacheGate
open SearchExit CacheNested RelationPath CacheEvidence

-- Outer none is missing evidence. Inner none is a known empty cell.
abbrev States := Option (List (Option Result))

def fits (ts : List String) : Option Result → Bool
  | none => true
  | some v => ts.contains (rbs v)

def gate (ts : List String) : States → Bool
  | none => false
  | some zs => !zs.isEmpty && zs.all (fits ts)

def releaseRow (ts : List String) (zs : States) (original : List Bundle.Member) :=
  if gate ts zs && original.contains (row ts) then some (row ts) else none

variable {S : Type} {send : Send S Result} {q : S → Result}

theorem criterion (api : Contracts send) (bang : Bang send q)
    (generated : emit f .results = some ts) (zs : List (Option Result)) :
    gate ts (some zs) = true ↔ zs ≠ [] ∧
      ∀ z ∈ zs, ∀ ys v final, Complete send q z ys (.returned v) final → rbs v ∈ ts := by
  simp only [gate,Bool.and_eq_true_iff,List.all_eq_true]
  have eq : (!zs.isEmpty) = true ↔ zs ≠ [] := by cases zs <;> simp
  rw [eq]
  apply and_congr_right
  intro _
  apply forall_congr'
  intro z
  apply forall_congr'
  intro _
  rw [resumedCriterion api bang generated z]
  cases z <;> simp [fits]

theorem approved (api : Contracts send) (bang : Bang send q)
    (generated : emit f .results = some ts)
    (ok : releaseRow ts states original = some m) :
    m = row ts ∧ m ∈ original ∧ ∃ zs, states = some zs ∧ zs ≠ [] ∧
      ∀ z ∈ zs, ∀ ys v final, Complete send q z ys (.returned v) final → rbs v ∈ ts := by
  unfold releaseRow at ok
  split at ok
  · rename_i h
    obtain ⟨g,mem⟩ := Bool.and_eq_true_iff.mp h
    cases ok
    cases states with
    | none => contradiction
    | some zs => exact ⟨rfl,by simpa using mem,zs,rfl,(criterion api bang generated zs).mp g⟩
  · contradiction
#print axioms criterion
#print axioms approved
end CacheGate

open CacheGate CacheEvidence SearchExit OwnerEffects

def subsets {α : Type} : List α → List (List α)
  | [] => [[]]
  | a::as => let rest := subsets as; rest ++ rest.map (a :: ·)

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let facts ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "search_exits.json")) >>= Lean.fromJson? (α := List Facts))
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_effects.json")) >>= Lean.fromJson? (α := Suite))
  let f :: _ := facts | throw (IO.userError "facts")
  let some ts := emit f .results | throw (IO.userError "facts")
  let ms : List Model := [.story,.comment,.topic]
  let fs : List Family := [.plain,.proxy,.association]
  let cells := none :: ((ms.map Result.array ++ fs.flatMap (fun f => ms.map (Result.rel f))).map some)
  let inputs := subsets cells
  let valid := inputs.filter (fun zs => gate ts (some zs))
  unless inputs.length == 8192 && valid.length == 2047 && suite.cases.length == 35 do
    throw (IO.userError "inventory")
  let mut hits := 0
  for s in suite.cases do
    if (releaseRow ts none s.actual).isSome then throw (IO.userError "unknown")
    let live := s.actual.contains (row ts)
    for zs in inputs do
      let output := releaseRow ts (some zs) s.actual
      let good := live && !zs.isEmpty && !zs.contains (some (.array .story)) &&
        !zs.contains (some (.array .comment))
      unless output.isSome == good do throw (IO.userError s.name)
      if output.isSome then hits := hits+1
  unless hits == 14329 do throw (IO.userError "projection")
  IO.println (inputs.length,valid.length,hits)
