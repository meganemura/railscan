import Lean
namespace Projection
structure Slot where
  key : String
  before : String
  proposal : Option String
  after : String
  deriving Lean.FromJson

def project (s : Slot) :=
  if s.before == "untyped" then s.proposal.getD s.before else s.before

def check (xs : List Slot) := xs.all (fun s => s.after == project s)

theorem preserve (h : check xs = true) (mem : s ∈ xs) (known : s.before ≠ "untyped") :
    s.after = s.before := by
  have ok := List.all_eq_true.mp h s mem
  simpa [project,known] using ok

theorem provenance (h : check xs = true) (mem : s ∈ xs) (new : s.after ≠ s.before) :
    s.before = "untyped" ∧ s.proposal = some s.after := by
  have base : s.before = "untyped" := by
    apply Classical.byContradiction
    intro bad
    exact new (preserve h mem bad)
  have ok := List.all_eq_true.mp h s mem
  cases hp : s.proposal <;> simp [project,hp,base] at ok <;> simp_all
#print axioms preserve
#print axioms provenance
end Projection
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let xs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Projection.Slot))
  unless xs.length == 943 && (xs.map (·.key)).eraseDups.length == 943 &&
      Projection.check xs do throw (IO.userError "invalid projection")
  IO.println (xs.filter (fun s => s.after != s.before)).length
