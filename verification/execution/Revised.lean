import Rules
namespace RecordHeap.Rules

-- Keep a missing element distinct from a missing container.
def Elements (member : α → Prop) (nullable : Bool) (xs : List (Option α)) :=
  ∀ x ∈ xs, Contains member nullable x

theorem nullableElements (member : α → Prop) (xs : List (Option α)) :
    Elements member true xs ↔ ∀ x, some x ∈ xs → member x := by
  constructor
  · exact fun h x hx => h (some x) hx
  · intro h y hy
    cases y with
    | none => rfl
    | some v => exact h v hy

theorem missingElement (member : α → Prop) :
    ¬Elements member false [none] ∧ Elements member true [none] := by
  simp [Elements,Contains]

theorem enumNullable (raw : Option String) (decode : String → Option String)
    (allowed : String → Prop) (images : ∀ x y, decode x = some y → allowed y) :
    Contains allowed true (raw.bind decode) := by
  cases raw with
  | none => rfl
  | some x =>
    change Contains allowed true (decode x)
    cases e : decode x with
    | none => rfl
    | some y => exact images x y e

theorem optionalProxy (result : Option Shape) :
    Contains (· = Shape.proxy) true result ↔ result = none ∨ result = some .proxy := by
  cases result <;> simp [Contains]

theorem optionalRecords (result : Option Shape) :
    Contains (· = Shape.records) true result ↔ result = none ∨ result = some .records := by
  cases result <;> simp [Contains]

#print axioms nullableElements
#print axioms missingElement
#print axioms enumNullable
#print axioms optionalProxy
#print axioms optionalRecords
end RecordHeap.Rules
