import RegisterPath
open RegisterPath DatedDocument
namespace FixtureHead

def first (xs : List Value) : Value := xs.head?.getD (.atom .nil)

theorem byValidation {uri xs} (h : rejects uri (.array xs) = false) :
    ∃ s, first xs = .atom (.text s) := by
  obtain ⟨ys,eq,ne,_,items⟩ := validList h
  cases eq
  cases xs with
  | nil => contradiction
  | cons x xs => exact items x (by simp)

structure Row where
  entries : List String
  bound : Bool
  stable : Bool
  standard : Bool
  deriving Lean.FromJson

def check (r : Row) : Bool := r.bound && r.stable && r.standard && !r.entries.isEmpty

theorem fixture {r : Row} {actual : Value} (ok : check r)
    (link : r.bound → r.stable → r.standard →
      actual = first (r.entries.map fun s => .atom (.text s))) :
    ∃ s, actual = .atom (.text s) := by
  simp only [check,Bool.and_eq_true] at ok
  rw [link ok.1.1.1 ok.1.1.2 ok.1.2]
  cases e : r.entries with
  | nil =>
    have h := ok.2
    rw [e] at h
    contradiction
  | cons s ss => exact ⟨s,rfl⟩
example : first [] = .atom .nil := rfl
#print axioms fixture
#print axioms byValidation
end FixtureHead

def runRows : IO Unit := do
  let raw ← IO.FS.readFile "rows.json"
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List FixtureHead.Row))
  IO.println (Lean.toJson (rs.map FixtureHead.check)).compress
#eval runRows
