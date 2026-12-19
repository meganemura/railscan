namespace Score
inductive Ty where
  | int | float | decimal
deriving DecidableEq, Repr
open Ty
-- Normal arithmetic only. No assertion about overflow, termination or precision.
def promote : Ty → Ty → Ty
  | decimal, _ | _, decimal => decimal
  | float, _ | _, float => float
  | _, _ => int

inductive Expr where
  | atom (t : Ty)
  | arith (x y : Expr)
  | choose (x y : Expr)
  | toFloat (x : Expr)
  | fail
open Expr
inductive Eval : Expr → Ty → Prop where
  | atom : Eval (.atom t) t
  | arith : Eval x a → Eval y b → Eval (.arith x y) (promote a b)
  | left : Eval x a → Eval (.choose x y) a
  | right : Eval y b → Eval (.choose x y) b
  | convert : Eval x a → Eval (.toFloat x) float

def infer : Expr → List Ty
  | atom t => [t]
  | arith x y => (infer x).flatMap fun a => (infer y).map (promote a)
  | choose x y => infer x ++ infer y
  | toFloat _ => [float]
  | fail => []

theorem sound (h : Eval x a) : a ∈ infer x := by
  induction h with
  | arith _ _ ih jh => exact List.mem_flatMap.mpr ⟨_, ih, List.mem_map.mpr ⟨_,jh,rfl⟩⟩
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih
  | atom | convert => simp [infer]

def i := atom int
def f := atom float
def d := atom decimal
def confidence :=
  let left := arith d (arith (arith i d) d)
  let right := arith d (toFloat d)
  let under := arith f (arith (arith f d) d)
  choose i (choose fail (choose (arith (arith left right) under) i))
def hotness :=
  let base := arith (choose i f) f
  let points := choose i (arith (choose i f) f)
  let order := toFloat (choose (arith i points) i)
  arith (arith (arith order i) base) (arith f i)

theorem confidence_bound (h : Eval confidence t) : t = int ∨ t = decimal := by
  have m := sound h
  simp [confidence,infer,i,d,f,promote] at m
  grind
theorem hotness_bound (h : Eval hotness t) : t = float := by
  have m := sound h
  simpa [hotness,infer,i,f,promote] using m

def render : Ty → String
  | int => "::Integer"
  | float => "::Float"
  | decimal => "::BigDecimal"
end Score
#print axioms Score.sound
#print axioms Score.confidence_bound
#print axioms Score.hotness_bound
open Score
def main : IO Unit := do
  for e in [confidence,hotness] do
    IO.println (String.intercalate " | " ((infer e).eraseDups.map render))
