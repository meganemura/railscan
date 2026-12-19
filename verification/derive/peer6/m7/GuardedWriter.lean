import ReaderPhase
namespace GuardedWriter
open ReaderPhase

structure Result (V : Type) where
  stored : Option V
  returned : V
  expression : V

def step (guard : V → Bool) (err : V) (old : Option V) (x : V) : Result V :=
  if guard x then ⟨some x,x,x⟩ else ⟨old,err,x⟩

theorem projections (guard : V → Bool) (err : V) (old : Option V) (x : V) :
    let r := step guard err old x
    r.expression = x ∧
    (guard x = true → r.stored = some x ∧ r.returned = x) ∧
    (guard x = false → r.stored = old ∧ r.returned = err) := by
  simp only [step]
  split <;> simp_all

def trace (guard : V → Bool) : List V → List (Event V)
  | [] => []
  | x :: xs =>
    if guard x then .write (some x) :: .expose :: trace guard xs
    else .expose :: trace guard xs

theorem dominated {guard : V → Bool} {p : V → Prop}
    (implies : ∀ x, guard x = true → p x) (xs : List V) :
    ∀ v, Event.write (some v) ∈ trace guard xs → p v := by
  induction xs with
  | nil => simp [trace]
  | cons x xs ih =>
    intro v mem
    simp only [trace] at mem
    split at mem
    · rename_i h
      simp at mem
      rcases mem with rfl | t
      · exact implies _ h
      · exact ih _ t
    · exact ih _ (by simpa using mem)

theorem fromNew {guard : V → Bool} {p : V → Prop}
    (implies : ∀ x, guard x = true → p x) (xs : List V) :
    safe p true none (.expose :: trace guard xs) := by
  exact ⟨rfl,nullableClosed rfl (dominated implies xs)⟩

theorem fromPresent {guard : V → Bool} {p : V → Prop}
    (implies : ∀ x, guard x = true → p x) (xs : List V) (present : p old) :
    safe p false (some old) (trace guard xs) := by
  apply sound (cell := some old) (p := p) present (dominated implies xs)
  change check false false (trace guard xs) = true
  induction xs with
  | nil => rfl
  | cons x xs ih => simp only [trace]; split <;> simp [check,ih]

def execute (guard : V → Bool) (err : V) (old : Option V) (xs : List V) :=
  xs.foldl (fun cell x => (step guard err cell x).stored) old

theorem finalCell {guard : V → Bool} {p : V → Prop} (err : V)
    (implies : ∀ x, guard x = true → p x) (xs : List V)
    (start : fits p nullable old) : fits p nullable (execute guard err old xs) := by
  induction xs generalizing old with
  | nil => exact start
  | cons x xs ih =>
    apply ih (old := (step guard err old x).stored)
    unfold step
    split
    · exact implies x (by assumption)
    · exact start

#print axioms fromNew
#print axioms fromPresent
#print axioms finalCell
end GuardedWriter

namespace GuardedWriter
open ReaderPhase

-- Characterize the entire storage transformer, including unobserved
-- writers. Preserving type does not require failed writes to be no-ops.
def invariant (next : Option V → V → Option V) (p : V → Prop) (nullable : Bool) :=
  ∀ s, fits p nullable s → ∀ xs : List V, fits p nullable (xs.foldl next s)

theorem localCriterion {next : Option V → V → Option V} :
    invariant next p nullable ↔
    ∀ s x, fits p nullable s → fits p nullable (next s x) := by
  constructor
  · intro h s x ok
    exact h s ok [x]
  · intro h s ok xs
    induction xs generalizing s with
    | nil => exact ok
    | cons x xs ih => exact ih _ (h s x ok)

theorem guardCriterion {guard : V → Bool} {p : V → Prop} (err : V) :
    invariant (fun s x => (step guard err s x).stored) p true ↔
    ∀ x, guard x = true → p x := by
  constructor
  · intro inv x yes
    have ok := inv none rfl [x]
    simpa [step,yes,fits] using ok
  · intro implies s ok xs
    exact finalCell err implies xs ok

theorem rejectedWrite {next : Option V → V → Option V}
    (bad : next none x = some x) (wrong : ¬ p x) : ¬invariant next p true := by
  intro inv
  have ok := localCriterion.mp inv none x rfl
  rw [bad] at ok
  exact wrong ok

#print axioms guardCriterion
end GuardedWriter
