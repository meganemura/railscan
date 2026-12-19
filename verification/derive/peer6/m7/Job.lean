import Dirty
namespace Job
structure Site where
  owner : String
  job : String
  guards : List String
  name : String
  deriving Lean.FromJson

def ready (fs : List Dirty.Fact) (c : Site) :=
  c.guards.all fun g => g == "previously_new_record?" ||
    fs.any fun f => f.owner == c.owner && f.name == g && (Dirty.check f).isSome

def emit (fs : List Dirty.Fact) (c : Site) :=
  if ready fs c then some ("(::" ++ c.job ++ " | false | nil)") else none

inductive Value where
  | nil | aborted | instance (name : String) | other
inductive Enqueue (job : String) : Value → Prop
  | yes : Enqueue job (.instance job)
  | no : Enqueue job .aborted

inductive Eval (job : String) : List Bool → Value → Prop
  | skip : Eval job [] .nil
  | next : Eval job rest v → Eval job (false::rest) v
  | send : Enqueue job v → Eval job (true::rest) v

theorem normal (ok : emit fs c = some ty) (run : Eval c.job flags v) :
    ty = "(::" ++ c.job ++ " | false | nil)" ∧
    (v = .instance c.job ∨ v = .aborted ∨ v = .nil) := by
  constructor
  · simp [emit] at ok
    exact ok.2.symm
  · induction run with
    | skip => simp
    | next _ ih => exact ih
    | send r => cases r <;> simp

theorem dependencies (ok : emit fs c = some ty) (g : String) (mem : g ∈ c.guards)
    (dirty : g ≠ "previously_new_record?") :
    ∃ f ∈ fs, f.owner = c.owner ∧ f.name = g ∧ (Dirty.check f).isSome = true := by
  simp [emit,ready] at ok
  have h := ok.1 g mem
  simp [dirty,and_assoc] at h
  exact h
#print axioms normal
#print axioms dependencies
end Job
open Job
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "dirty.json")) >>= Lean.fromJson? (α := List Dirty.Fact))
  let sites ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "jobs.json")) >>= Lean.fromJson? (α := List Site))
  let mut raw := ""
  for c in sites do
    let some ty := emit fs c | throw (IO.userError c.name)
    for g in c.guards do
      if g != "previously_new_record?" then
        let fewer := fs.filter fun f => f.owner != c.owner || f.name != g
        unless (emit fewer c).isNone do throw (IO.userError g)
    raw := raw ++ s!"class ::{c.job}\nend\nclass ::{c.owner}\n  def {c.name}: () -> {ty}\nend\n"
  IO.FS.writeFile (dir ++ "job.rbs") raw
