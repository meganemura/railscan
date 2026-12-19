import Audit
open Body
namespace Initial

inductive Entry where | raw | constructed
def field (value : V) : Entry → V
  | .raw => .null
  | .constructed => value

theorem exactBound (value : V) (T : Audit.TypeSet) (ok : T value)
    (possible : Entry → Prop) :
    (∀ e, possible e → T (field value e)) ↔ (possible .raw → T .null) := by
  constructor
  · intro h
    exact h .raw
  · intro h e possibleEntry
    cases e
    · exact h possibleEntry
    · exact ok

def approved (names : List String) (key : String) := key ∉ names

theorem mustNotReturn (names : List String) (key : String)
    (normal : Prop) (complete : normal → key ∈ names)
    (checked : approved names key) : ¬ normal :=
  fun h => checked (complete h)

theorem missed : approved [] "fail" ∧ field (.num 1) .raw ≠ .num 1 := by
  simp [approved,field]

#print axioms exactBound
#print axioms mustNotReturn
#print axioms missed
end Initial
