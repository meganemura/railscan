import Lean.Data.Json
open Lean
namespace DefaultCount

structure Row where
  key : String
  value : String
  seed : Int
  result : String
  deriving FromJson

def check (r : Row) :=
  r.key == "::String" && r.value == "::Integer" && r.seed == 0 && r.result == "::String"

abbrev Store := String → Option Int

def count (s : Store) (k : String) : Int := (s k).getD 0

def bump (s : Store) (k : String) : Store :=
  fun j => if j = k then some (count s k + 1) else s j

def label (s : Store) (k : String) :=
  if count (bump s k) k > 1 then k ++ "-" ++ toString (count (bump s k) k) else k

inductive Trace : Store → Prop
  | start : Trace (fun _ => none)
  | step : Trace s → Trace (bump s k)

theorem update (s : Store) (k j : String) :
    count (bump s k) j = count s j + (if j = k then 1 else 0) := by
  by_cases h : j = k <;> simp [count,bump,h]

theorem invariant (t : Trace s) : ∀ k, 0 ≤ count s k := by
  induction t with
  | start => intro k; simp [count]
  | step _ ih =>
    intro k
    rw [update]
    exact Int.add_nonneg (ih k) (by split <;> decide)

theorem normal (ok : check r = true) (t : Trace s) (k : String) :
    r.key = "::String" ∧ r.value = "::Integer" ∧ r.result = "::String" ∧
    0 < count (bump s k) k ∧ (label s k = k ↔ count s k = 0) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1.1.1,ok.1.1.2,ok.2,?_,?_⟩
  · have := invariant t k
    simp only [update, ↓reduceIte]
    omega
  · have := invariant t k
    simp only [label,update,↓reduceIte]
    split
    · rename_i h
      have ne : k ++ "-" ++ toString (count s k + 1) ≠ k := by
        intro eq
        have size := congrArg String.length eq
        simp only [String.length_append,show "-".length = 1 from rfl] at size
        omega
      rw [iff_false_intro ne, false_iff]
      omega
    · simp
      omega

-- Numbering per key cannot guarantee globally unique strings.
example : label (bump (fun _ => none) "a") "a" =
    label (bump (bump (fun _ => none) "a") "a") "a-2" := by decide
#print axioms normal
end DefaultCount
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List DefaultCount.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map DefaultCount.check)).compress
