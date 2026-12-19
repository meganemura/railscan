import Body
open Body
namespace Commit

-- Projection: two rows initially at version false, each assigned true once.
-- A nil returned by an inner update! need not abort the outer transaction.
inductive Save where
  | wrote | canceledBeforeSave
  deriving Lean.FromJson

inductive Finish where
  | commit | canceledBeforeCommit
  deriving Lean.FromJson

structure Trace where
  first : Save
  last : Save
  finish : Finish
  deriving Lean.FromJson

def changed : Save → Bool
  | .wrote => true
  | .canceledBeforeSave => false

def answer (s : Save) : V := if changed s then .bool true else .null

def close (mode : Finish) (before staged : α) (v : V) : V × α :=
  match mode with
  | .commit => (v,staged)
  | .canceledBeforeCommit => (.null,before)

def observe (t : Trace) :=
  let a := answer t.first
  let b := answer t.last
  ([a,b], close t.finish [false,false] [changed t.first,changed t.last] b)

theorem nilAmbiguous :
    let a := observe ⟨.wrote,.canceledBeforeSave,.commit⟩
    let b := observe ⟨.wrote,.wrote,.canceledBeforeCommit⟩
    a.2.1 = .null ∧ b.2.1 = .null ∧ a.2.2 ≠ b.2.2 := by exact ⟨rfl,rfl,by decide⟩

theorem firstDurable (t : Trace) :
    (observe t).2.2.head? = some true ↔ t.first = .wrote ∧ t.finish = .commit := by
  rcases t with ⟨a,b,f⟩
  cases a <;> cases f <;> simp [observe, close, changed]

theorem closePreserves (P : V → Prop) (nullable : P .null) (normal : P v)
    (mode : Finish) (before staged : α) : P (close mode before staged v).1 := by
  cases mode
  · exact normal
  · exact nullable

#print axioms nilAmbiguous
#print axioms firstDurable
#print axioms closePreserves
end Commit

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let t ← IO.ofExcept (Lean.Json.parse line >>= Lean.fromJson? (α := Commit.Trace))
    IO.println (Lean.toJson (Commit.observe t)).compress
