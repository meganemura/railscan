import Lean.Data.Json
namespace DriveDomain

structure Guard where
  fallback : String
  allowed : List String
  deriving Lean.FromJson

def accepts (g : Guard) (x : Option String) :=
  g.allowed.contains (x.getD g.fallback)

def inputs (g : Guard) (x : Option String) :=
  x = none ∨ ∃ s ∈ g.allowed, x = some s

theorem exactDomain (g : Guard) (h : g.fallback ∈ g.allowed) (x : Option String) :
    accepts g x = true ↔ inputs g x := by
  cases x <;> simp [accepts,inputs,h]

inductive Run (m s : Guard) (x y : Option String) : List String → Prop where
  | success : accepts m x = true → accepts s y = true →
      Run m s x y [x.getD m.fallback,y.getD s.fallback]

theorem wrapper (hm : m.fallback ∈ m.allowed) (hs : s.fallback ∈ s.allowed) :
    (∃ events, Run m s x y events) ↔ inputs m x ∧ inputs s y := by
  rw [← exactDomain m hm, ← exactDomain s hs]
  constructor
  · rintro ⟨_,h⟩
    cases h with | success a b => exact ⟨a,b⟩
  · rintro ⟨a,b⟩
    exact ⟨_,.success a b⟩

def emit (g : Guard) :=
  if accepts g none then "(" ++ String.intercalate " | " (g.allowed.map (":" ++ ·)) ++ ")"
  else ""
#print axioms wrapper
end DriveDomain

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List DriveDomain.Guard))
  IO.println (Lean.toJson (cases.map DriveDomain.emit)).compress
