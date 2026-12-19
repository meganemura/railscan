import TagBuffer
open TagBuffer
namespace TagExit
structure Site where
  name : String
  inlineBlock : Bool
  forward : Bool
  escapes : List String
  deriving Lean.FromJson

structure Case extends Site where
  before : Bool
  after : Bool
  deriving Lean.FromJson

structure Batch where
  rows : List Site
  synthetic : List Case
  deriving Lean.FromJson

def localSite (s : Site) := s.inlineBlock && !s.forward && s.escapes.isEmpty

-- The Ruby bridge owes coverage for every non-local transfer, including
-- effects of arguments, dynamic calls and blocks supplied by other code.
def covers (s : Site) (regular : Bool) :=
  regular = false → s.inlineBlock = false ∨ s.forward = true ∨ s.escapes ≠ []

theorem atCall (ok : check l = true) (accepted : localSite s = true)
    (complete : covers s regular) (run : Finish regular input v) : denotes l v := by
  cases regular with
  | true => exact normal ok run
  | false =>
    have h := complete rfl
    simp [localSite] at accepted
    simp [accepted.1.1,accepted.1.2,accepted.2] at h

def retain (c : Case) := c.after || (!localSite c.toSite && c.before)

theorem keepDiagnostic (guard : localSite c.toSite = false) (prior : c.before = true) :
    retain c = true := by simp [retain,guard,prior]
#print axioms atCall
#print axioms keepDiagnostic
end TagExit
open TagExit
def main (args : List String) : IO Unit := do
  let b ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Batch))
  let xs := b.synthetic
  unless b.rows.length == 19 && b.rows.all localSite && xs.length == 38 &&
    (xs.filter (·.before)).length == 30 && (xs.filter (·.after)).length == 8 &&
    (xs.filter retain).length == 15 &&
    xs.all (fun x => localSite x.toSite || (x.before && !x.after && x.escapes == ["break_node"])) do
      throw (IO.userError "exit gate")
  IO.println "19 local shapes; 15 diagnostic removals retained as candidates, 7 blocked"
