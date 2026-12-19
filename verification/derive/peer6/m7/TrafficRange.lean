import Lean.Data.Json
namespace TrafficRange

-- COUNT rows in the selected interval, or in a joined period.
structure Counts where
  votes : Nat
  comments : Nat
  stories : Nat
  deriving Lean.FromJson

def activity (r : Counts) := r.votes + r.comments * 10 + r.stories * 20
def maxInt : Nat := 9223372036854775807

theorem bounded (r : Counts) (h : activity r ≤ maxInt) :
    r.comments * 10 ≤ maxInt ∧ r.stories * 20 ≤ maxInt ∧
    r.votes + r.comments * 10 ≤ maxInt := by
  unfold activity at h
  omega

def aggregate (combine : Nat → Nat → Nat) : List (Option Nat) → Option Nat
  | [] => none
  | none::rest => aggregate combine rest
  | some n::rest =>
    match aggregate combine rest with
    | none => some n
    | some m => some (combine n m)

def endpoints (xs : List (Option Nat)) := (aggregate min xs,aggregate max xs)

def aligned : Option Nat × Option Nat → Prop
  | (none,none) => True
  | (some lo,some hi) => lo ≤ hi
  | _ => False

theorem correlated (xs : List (Option Nat)) : aligned (endpoints xs) := by
  induction xs with
  | nil => trivial
  | cons x xs ih =>
    cases x with
    | none => exact ih
    | some n =>
      unfold endpoints
      simp only [aggregate]
      cases l : aggregate min xs <;> cases h : aggregate max xs <;>
        simp [endpoints,l,h,aligned] at ih ⊢ <;> omega

def rbs := "([nil, nil] | [::Integer, ::Integer])"

inductive Contains : String → Option Nat × Option Nat → Prop where
  | empty : Contains rbs (none,none)
  | pair : Contains rbs (some l,some h)

theorem rangeResult (xs : List (Option Nat)) : Contains rbs (endpoints xs) := by
  have h := correlated xs
  cases he : endpoints xs with
  | mk lo hi =>
    rw [he] at h
    cases lo <;> cases hi <;> first | constructor | contradiction

example : ¬Contains rbs (none,some 1) := by intro h; cases h

structure Sample where
  current : Counts
  periods : List Counts
  low : Option Nat
  high : Option Nat
  total : Nat
  deriving Lean.FromJson

def check (s : Sample) :=
  activity s.current ≤ maxInt && s.periods.all (fun r => activity r ≤ maxInt) &&
  s.total == activity s.current &&
  endpoints (s.periods.map fun r => some (activity r)) == (s.low,s.high)

theorem highPresent (ok : Contains rbs (lo,hi)) (guard : lo ≠ none) :
    ∃ n, hi = some n := by
  cases ok with
  | empty => contradiction
  | pair => exact ⟨_,rfl⟩

theorem lowPresent (ok : Contains rbs (lo,hi)) (guard : hi ≠ none) :
    ∃ n, lo = some n := by
  cases ok with
  | empty => contradiction
  | pair => exact ⟨_,rfl⟩

-- The two local names must stay linked to the same evaluation.
example : Contains rbs (some 7,some 7) ∧ Contains rbs (none,none) ∧
    ¬Contains rbs (some 7,none) := by
  exact ⟨.pair,.empty,fun h => by cases h⟩

theorem checked (ok : check s = true) :
    Contains rbs (s.low,s.high) ∧ s.total ≤ maxInt := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  exact ⟨ok.2 ▸ rangeResult _,ok.1.2.symm ▸ ok.1.1.1⟩
#print axioms checked
#print axioms highPresent
#print axioms bounded
#print axioms correlated
#print axioms rangeResult
end TrafficRange

open TrafficRange
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Sample))
  unless !rows.isEmpty && rows.all check do throw (IO.userError "sample")
  for r in rows do
    if check { r with total := r.total + 1 } ||
        check { r with low := none, high := some 1 } ||
        check { r with current := ⟨maxInt,1,0⟩, total := maxInt + 10 } then
      throw (IO.userError "control")
  IO.FS.writeFile (args.drop 1).head!
    s!"module ::TrafficHelper\n  def self.traffic_range: () -> {rbs}\n  def self.current_activity: () -> ::Integer\nend\n"
