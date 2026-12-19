import Lean.Data.Json
namespace Revoke
abbrev Edge := Nat × Nat
inductive Affected (roots : List Nat) (edges : List Edge) : Nat → Prop where
  | root : i ∈ roots → Affected roots edges i
  | next : (i,j) ∈ edges → Affected roots edges i → Affected roots edges j

def step (edges : List Edge) (xs : List Nat) :=
  (xs ++ (edges.filter (fun e => xs.contains e.1)).map Prod.snd).eraseDups

def grow (edges : List Edge) (xs : List Nat) : Nat → List Nat
  | 0 => xs
  | n+1 => step edges (grow edges xs n)

theorem justified (h : i ∈ grow es xs n) : Affected xs es i := by
  induction n generalizing i with
  | zero => exact .root h
  | succ n ih =>
    simp [grow,step] at h
    rcases h with old | ⟨j,edge,mem⟩
    · exact ih old
    · exact .next edge (ih mem)

abbrev closed (es : List Edge) (xs ys : List Nat) :=
  (∀ i ∈ xs, i ∈ ys) ∧ (∀ e ∈ es, e.1 ∈ ys → e.2 ∈ ys)

theorem exactCut (ok : closed es xs (grow es xs n)) :
    i ∈ grow es xs n ↔ Affected xs es i := by
  refine ⟨justified,fun h => ?_⟩
  induction h with
  | root h => exact ok.1 _ h
  | next edge _ ih => exact ok.2 _ edge ih
end Revoke
#print axioms Revoke.exactCut
open Lean Revoke
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok (roots,edges) := Json.parse raw >>= fromJson? (α := List Nat × List Edge)
    | throw (IO.userError "bad dependencies")
  let result := grow edges roots edges.length
  letI : Decidable (closed edges roots result) := by unfold closed; infer_instance
  if closed edges roots result then IO.println (toJson result).compress
  else throw (IO.userError "incomplete")
