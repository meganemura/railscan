import Lean.Data.Json
namespace CompareTypes
-- A clause requires every atom, and a union requires one clause.
-- Atoms have no assumed hierarchy. This is a sufficient test only.
abbrev DNF := List (List String)
def denotes (holds : String → Prop) (a : DNF) :=
  ∃ c ∈ a, ∀ x ∈ c, holds x

def implies (a b : DNF) :=
  a.all fun c => b.any fun d => d.all c.contains

theorem sound {a b : DNF} (h : implies a b = true) (holds : String → Prop) :
    denotes holds a → denotes holds b := by
  simp [implies] at h
  rintro ⟨c,hc,ok⟩
  obtain ⟨d,hd,sub⟩ := h c hc
  exact ⟨d,hd,fun x hx => ok x (sub x hx)⟩

structure Row where
  index : Nat
  left : DNF
  right : DNF
  deriving Lean.FromJson

def compareRow (r : Row) : String :=
  if r.left.isEmpty || r.right.isEmpty then "not_compared"
  else if implies r.left r.right then
    if implies r.right r.left then "equivalent" else "left_implies"
  else if implies r.right r.left then "right_implies" else "unknown"

theorem equivalent {r} (h : compareRow r = "equivalent") (holds : String → Prop) :
    denotes holds r.left ↔ denotes holds r.right := by
  unfold compareRow at h
  split at h
  · contradiction
  · split at h
    · rename_i l
      split at h
      · rename_i rr
        exact ⟨sound l holds,sound rr holds⟩
      · contradiction
    · split at h <;> contradiction
#print axioms sound
#print axioms equivalent
end CompareTypes
open Lean CompareTypes
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "input")
  let rows ← IO.ofExcept (fromJson? (α := List Row) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  unless rows.length == 262 && decide (rows.map Row.index).Nodup &&
    rows.all (fun r => r.index < 284 && (r.left ++ r.right).all fun c => !c.isEmpty) do
    throw (IO.userError "invalid cohort")
  IO.println (toJson (rows.map compareRow)).compress
