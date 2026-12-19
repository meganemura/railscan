import Lean.Data.Json
namespace Indexed

-- Any finite normal outcome of the two early exits or final expression.
-- Setter effects may raise. No claim of totality or heap preservation.
inductive Hydrate {α : Type} : Option α → Option α → Prop
| absent : Hydrate none none
| early (x) : Hydrate (some x) (some x)
| tail (x) : Hydrate (some x) (some x)

theorem identity {α : Type} {x y : Option α} (h : Hydrate x y) : x = y := by
  cases h <;> rfl

inductive Expr
| read
| via (inner : Expr)
| window (inner : Expr)
| literal (i : Int) (inner : Expr)

structure World (α : Type) where
  read : Int → Option α
  offset : Int
  size : Int

inductive Normal {α : Type} (w : World α) : Expr → Int → Option α → Prop
| read (i) : Normal w .read i (w.read i)
| via {e i x y} : Normal w e i x → Hydrate x y → Normal w (.via e) i y
| outside {e i j} : j = (if i < 0 then i + w.size else i) →
    ¬(0 ≤ j ∧ j < w.size) → Normal w (.window e) i none
| inside {e i j y} : j = (if i < 0 then i + w.size else i) →
    0 ≤ j ∧ j < w.size → Normal w e (w.offset + j) y → Normal w (.window e) i y
| literal {e i j y} : Normal w e j y → Normal w (.literal j e) i y

def deps : Expr → List String
| .read => ["element_domain","integer_index","unique_target"]
| .via e => "hydrate_identity" :: deps e
| .window e => "window_state" :: deps e
| .literal _ e => "literal_dispatch" :: deps e

theorem bound {α : Type} {w : World α} {P : α → Prop}
    (facts : ∀ i v, w.read i = some v → P v)
    {e i y} (run : Normal w e i y) : ∀ v, y = some v → P v := by
  induction run with
  | read i => exact facts i
  | via _ h ih => rw [← identity h]; exact ih
  | outside => simp
  | inside _ _ _ ih => exact ih
  | literal _ ih => exact ih

def enabled (cut : List String) (e : Expr) :=
  (deps e).all fun k => !cut.contains k

theorem intact {cut e} (h : enabled cut e = true) :
    ∀ k ∈ deps e, k ∉ cut := by simpa [enabled] using h

def plan : List Expr :=
  let base := Expr.via .read
  [base, .literal 0 base, .literal (-1) base,
   .window base, .literal 0 (.window base), .literal (-1) (.window base)]

#print axioms bound
#print axioms intact
end Indexed

open Lean Indexed
def main (cut : List String) : IO Unit :=
  IO.println (toJson (plan.map fun e => (enabled cut e, deps e))).compress
