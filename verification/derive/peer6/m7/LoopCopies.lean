import Lean
import ParamFetch
import NormalUnion
namespace LoopCopies
open ParamFetch
open HashFetch (Cell)

inductive Op where
  | unknown (dst : Cell)
  | integer (dst : Cell)
  | copy (dst src : Cell)
  | either (dst first second : Cell)
  | orEq (dst src : Cell)
  deriving Lean.FromJson

def assign (a : Env) (d : Cell) (b : Bound) := transfer a (exactKey d) b

def step (a : Env) : Op → Env
  | .unknown d => assign a d none
  | .integer d => assign a d (some [.int])
  | .copy d k => assign a d (a k)
  | .either d j k => assign a d (merge (a j) (a k))
  | .orEq d k => assign a d (merge (a d) (a k))

variable {V : Type}
inductive Eval (I : V → Prop) (truth : V → Bool) (s : Heap V) : Op → Heap V → Prop where
  | unknown : Eval I truth s (.unknown d) (put s d v)
  | integer : I v → Eval I truth s (.integer d) (put s d v)
  | copy : s k = some v → Eval I truth s (.copy d k) (put s d v)
  | either : s j = some v ∨ s k = some v → Eval I truth s (.either d j k) (put s d v)
  | orEq : NormalUnion.Exit truth (fun x => s d = some x) (fun _ v => s k = some v) v →
      Eval I truth s (.orEq d k) (put s d v)

variable {I X : V → Prop} {truth : V → Bool}
theorem preserve (prior : Run I X s a) (e : Eval I truth s op t) :
    Run I X t (step a op) := by
  cases e with
  | unknown => exact .write prior (precise _) trivial
  | integer h => exact .write prior (precise _) (by simp [allows,h])
  | copy h => exact .write prior (precise _) (normal prior _ _ h)
  | either h =>
    apply Run.write prior (precise _)
    exact (union ..).mpr (h.imp (normal prior _ _) (normal prior _ _))
  | orEq h =>
    apply Run.write prior (precise _)
    apply (union ..).mpr
    cases h with
    | keep read _ => exact .inl (normal prior _ _ read)
    | assign _ _ read => exact .inr (normal prior _ _ read)

inductive Steps (I : V → Prop) (truth : V → Bool) : Heap V → List Op → Heap V → Prop where
  | done : Steps I truth s [] s
  | cons : Eval I truth s op t → Steps I truth t ops u → Steps I truth s (op::ops) u

theorem execute (past : Run I X s a) (e : Steps I truth s ops t) :
    Run I X t (ops.foldl step a) := by
  induction e generalizing a with
  | done => exact past
  | cons ev _ ih => exact ih (preserve past ev)

theorem certified (past : Run I X s a) (e : Steps I truth s ops t)
    (out : ops.foldl step a k = some [.int]) (read : t k = some v) : I v := by
  have h := normal (execute past e) k v read
  simpa [out,allows] using h
def exactInt : Bound → Bool
  | none => false
  | some tags => !tags.isEmpty && !tags.contains .arg

theorem joined (past : Run I X s a) (e : Steps I truth s ops t)
    (out : exactInt (ops.foldl step a k) = true) (read : t k = some v) : I v := by
  have h := normal (execute past e) k v read
  cases eq : ops.foldl step a k with
  | none => simp [eq,exactInt] at out
  | some tags =>
    simp [eq,exactInt] at out
    simp [eq,allows,out.2] at h
    exact h.2
#print axioms joined
#print axioms certified
end LoopCopies

open LoopCopies ParamFetch
def main : IO Unit := do
  let x := (0,"x")
  let y := (0,"y")
  let z := (0,"z")
  let shadow := (1,"x")
  let dst := (2,"@value")
  let good := (2,"@independent")
  let previous : Env := fun _ => none
  let initial : List Op := [.integer good,.unknown x,.copy y x,.copy z y]
  let examples : List (List Op × Bool) := [
    ([.copy dst z],false),
    ([.either dst good z],false),
    ([.integer dst,.orEq dst z],false),
    ([.integer shadow,.copy dst x],false),
    ([.unknown shadow,.integer x,.copy dst x],true),
    ([.integer x,.copy dst z],false),
    ([.copy dst z,.integer dst],true),
    ([.integer x,.either dst good x],true),
    ([.integer x,.integer dst,.orEq dst x],true)]
  for (ops,ok) in examples do
    let final := (initial ++ ops).foldl step previous
    unless (if ok then exactInt (final dst) else (final dst).isNone) do
      throw (IO.userError "wrong bound")
    unless final good == some [.int] do throw (IO.userError "unrelated")
