import Lean
import ThreadWindow
namespace ThreadPartition
open ThreadWindow
structure Row where
  id : Nat
  story : Nat
  width : Nat
  deriving DecidableEq, Lean.FromJson

def aligned (rows : List Row) :=
  rows.all fun row => row.width == count Row.story row.story rows

def selected (rows : List Row) (pos k : Nat) :=
  match rows[pos]? with
  | none => 0
  | some r => if r.story = k then r.width else 0

theorem bounded (ok : aligned xs = true) :
    selected xs pos k ≤ count Row.story k xs := by
  unfold selected
  split
  · exact Nat.zero_le _
  · rename_i r found
    have h := eq_of_beq (List.all_eq_true.mp ok r (List.mem_of_getElem? found))
    split
    · rename_i eq
      rw [h,eq]; exact Nat.le_refl _
    · exact Nat.zero_le _

def walk (rows : List Row) : List Nat → Nat
  | [] => 0
  | k::ks => let pos := walk rows ks; pos + selected rows pos k

theorem prefixTrace (ok : aligned xs = true) (ks : List Nat) :
    Cursor Row.story xs ks (walk xs ks) := by
  induction ks with
  | nil => exact .start
  | cons _ _ ih => exact .advance ih (bounded ok)

theorem present (ok : aligned xs = true) (unique : (k::ks).Nodup)
    (inside : i < selected xs (walk xs ks) k) :
    (xs[walk xs ks + i]?).isSome = true :=
  observed (prefixTrace ok ks) unique (bounded ok) inside

#print axioms present
end ThreadPartition
open ThreadPartition
def main (args : List String) : IO Unit := do
  let cases ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List (List Row)))
  unless cases.length == 364 && cases.all aligned do throw (IO.userError "alignment")
  for xs in cases do
    for r in xs do
      if aligned (xs.map fun x => if x.id == r.id then {x with width := x.width+1} else x) then
        throw (IO.userError "bad width")
