import TrafficLocals
open TrafficLocals TrafficRange
namespace TrafficFlow

inductive Expr where
  | pair | low | high | keep | gap
  | seq (a b : Expr)
  | choice (a b : Expr)
  deriving Lean.FromJson

inductive Exec : Expr → Locals → Locals → Prop where
  | assign : Exec .pair s (endpoints xs)
  | left : Exec .low s (x,s.2)
  | right : Exec .high s (s.1,y)
  | keep : Exec .keep s s
  | gap : Exec .gap s t
  | seq : Exec a s u → Exec b u t → Exec (.seq a b) s t
  | yes : Exec a s t → Exec (.choice a b) s t
  | no : Exec b s t → Exec (.choice a b) s t

def analyze : Expr → Bool → Bool
  | .pair, _ => true
  | .low, _ | .high, _ | .gap, _ => false
  | .keep, p => p
  | .seq a b, p => analyze b (analyze a p)
  | .choice a b, p => analyze a p && analyze b p

theorem preserves (exec : Exec e s t) (pre : flag = true → Contains rbs s)
    (ok : analyze e flag = true) : Contains rbs t := by
  induction exec generalizing flag with
  | assign => exact rangeResult _
  | left | right | gap => contradiction
  | keep => exact pre ok
  | seq _ _ ia ib => exact ib (ia pre) ok
  | yes _ ih => exact ih pre (Bool.and_eq_true_iff.mp ok).1
  | no _ ih => exact ih pre (Bool.and_eq_true_iff.mp ok).2

inductive Score where
  | half | rounded (n : Int)
  deriving Lean.FromJson

inductive Intensity : Locals → Score → Prop where
  | emptyLeft : Intensity (none,h) .half
  | emptyRight : Intensity (l,none) .half
  | equal : Intensity (some n,some n) .half
  | computed (different : l ≠ h) : Intensity (some l,some h) (.rounded n)

-- Only normal writes, ordinary signed integer column casting.
def encode : Score → Int
  | .half => 0
  | .rounded n => n

def cached : Option Int → Score
  | none => .half
  | some n => .rounded n

theorem pairedCall (exec : Exec e s (lo,hi)) (ok : analyze e false = true)
    (run : Intensity (lo,hi) value) :
    (lo = none ∧ hi = none ∧ value = .half) ∨
      ∃ l h, lo = some l ∧ hi = some h := by
  have h := preserves exec (by simp) ok
  cases h with
  | empty => cases run <;> exact .inl ⟨rfl,rfl,rfl⟩
  | pair => exact .inr ⟨_,_,rfl,rfl⟩

theorem reloaded (v : Score) : cached (some (encode v)) = .rounded (encode v) := rfl
example : cached (some (encode .half)) ≠ .half := by intro h; cases h

#print axioms pairedCall
#print axioms reloaded
end TrafficFlow

open TrafficFlow
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Expr))
  IO.println (Lean.toJson (rows.map fun x => analyze x false)).compress
