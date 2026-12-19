import ReaderBypass
open ReaderBypass
structure Sample where
  allocate : Bool
  failedGuard : Bool
  failReturns : Bool
  samples : List String
  deriving Lean.FromJson

def predict (s : Sample) :=
  ["written", if s.failedGuard then (if s.failReturns then "nil" else "raised") else "written"] ++
    if s.allocate then ["nil"] else []

def entry (s : Sample) : Entry := ⟨s.allocate,s.failedGuard,s.failReturns⟩

theorem covers (s : Sample) :
    "nil" ∈ predict s ↔ Reaches (entry s) none := by
  constructor
  · intro h
    simp [predict] at h
    by_cases alloc : s.allocate = true
    · exact .bypass alloc
    · by_cases g : s.failedGuard = true
      · by_cases r : s.failReturns = true
        · exact .fall g r
        · simp [g,r,alloc] at h
      · simp [g,alloc] at h
  · intro reach
    cases reach with
    | bypass a => simp [entry] at a; simp [predict,a]
    | fall g r => simp [entry] at g r; simp [predict,g,r]

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Sample))
  unless rows.length == 28 && rows.all (fun r => predict r == r.samples &&
      nonNil (entry r) == !r.samples.contains "nil") do throw (IO.userError "history mismatch")
  IO.println (rows.length,(rows.filter fun r => nonNil (entry r)).length)
#print axioms covers
