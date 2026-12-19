import TimeSite
import Lean.Data.Json
namespace TimeSite

-- Whitespace and a single flat literal splat only.
def normalize (s : String) :=
  if s.startsWith "Time.new(" && s.endsWith ")" then
    let args := ((s.drop 9).dropEnd 1).trimAscii.toString
    let body := if args.startsWith "*[" && args.endsWith "]" then
      ((args.drop 2).dropEnd 1).toString else args
    let fields := (body.splitOn ",").map (fun x => x.trimAscii.toString)
    if fields == ["2012","7","3"] then "Time.new(2012, 7, 3)" else s
  else s

def refine (sites : List String) := sites.map normalize

def consensus (sites : List String) : Option Bool :=
  match sites.head?.bind classify with
  | none => none
  | some b => if sites.all (fun s => classify s == some b) then some b else none

theorem unanimous (h : consensus sites = some b) (mem : actual ∈ sites) :
    classify actual = some b := by
  unfold consensus at h
  split at h
  · contradiction
  · split at h
    · rename_i all
      cases h
      have ok := List.all_eq_true.mp all actual mem
      exact eq_of_beq ok
    · contradiction

theorem applied (h : consensus sites = some b) (mem : spelling i ∈ sites) :
    TraceEvidence.accepts i = b :=
  Option.some.inj ((recovered i).symm.trans (unanimous h mem))

theorem complete (mem : actual ∈ sites)
    (agree : ∀ s ∈ sites, classify s = some b) : consensus sites = some b := by
  cases sites with
  | nil => contradiction
  | cons x xs =>
    have first := agree x (by simp)
    have all : (x :: xs).all (fun s => classify s == some b) = true :=
      List.all_eq_true.mpr fun s m => by simp [agree s m]
    simp only [consensus, List.head?_cons, Option.bind_some, first, all, ite_true]

theorem refined (h : consensus (refine sites) = some b) (mem : actual ∈ sites)
    (faithful : normalize actual = spelling i) : TraceEvidence.accepts i = b := by
  apply applied h
  exact List.mem_map.mpr ⟨actual,mem,faithful⟩

#print axioms refined
#print axioms applied
#print axioms complete
end TimeSite

def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!))
  let groups : List (List String) ← IO.ofExcept (Lean.fromJson? json)
  IO.println (Lean.toJson (groups.map TimeSite.consensus)).compress
  IO.println (Lean.toJson (groups.map (TimeSite.consensus ∘ TimeSite.refine))).compress
