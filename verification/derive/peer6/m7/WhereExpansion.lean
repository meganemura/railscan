import ScopeBody
open ScopeBody
namespace WhereExpansion

-- A required fragment contributes at least one positional argument.
-- An optional fragment may disappear. Keyword pairs form one fragment.
inductive Expand : List Bool → Nat → Prop where
  | stop : Expand [] 0
  | fixed (tail : Expand xs n) : Expand (true :: xs) (k + 1 + n)
  | spread (tail : Expand xs n) : Expand (false :: xs) (k + n)

def guaranteed (xs : List Bool) := xs.contains true

theorem zero (args : Expand xs n) (h : n = 0) : guaranteed xs = false := by
  induction args with
  | stop => rfl
  | fixed => omega
  | spread _ ih => exact ih (by omega)

theorem empty_iff (xs : List Bool) : Expand xs 0 ↔ guaranteed xs = false := by
  refine ⟨fun h => zero h rfl,?_⟩
  induction xs with
  | nil => exact fun _ => .stop
  | cons b xs ih =>
    cases b
    · exact fun h => .spread (k := 0) (ih h)
    · simp [guaranteed]

def actual (r : Expr) (n : Nat) :=
  if n = 0 then Expr.whereChain r else Expr.whereArgs r

theorem query (ok : guaranteed xs = true) (args : Expand xs n)
    (receiver : infer r = [.relation]) (run : Run (actual r n) v) :
    wrap v = .relation := by
  have pos : n ≠ 0 := by
    intro eq
    subst n
    exact Bool.noConfusion (ok.symm.trans ((empty_iff xs).mp args))
  exact normal (by simp [valid,actual,pos,infer,receiver,wrap]) run

theorem counter (h : guaranteed xs = false) :
    Expand xs 0 ∧ Run (actual .base 0) .chain :=
  ⟨(empty_iff xs).mpr h,.chain .start⟩

#print axioms query
#print axioms counter
end WhereExpansion

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List (List Bool)))
  IO.println (Lean.toJson (rows.map WhereExpansion.guaranteed)).compress

namespace WhereExpansion
-- Only discard a fragment with a separate zero-width witness.
inductive Fragment where
  | empty | optional | required

inductive Width : Fragment → Nat → Prop where
  | none : Width .empty 0
  | any : Width .optional k
  | some : Width .required (k+1)

inductive Total : List Fragment → Nat → Prop where
  | stop : Total [] 0
  | step : Width x k → Total xs n → Total (x::xs) (k+n)

theorem exactZero (args : Total xs n) (empty : ∀ x ∈ xs, x = .empty) : n = 0 := by
  induction args with
  | stop => rfl
  | @step x k xs n head _ ih =>
    have hx := empty x (by simp)
    subst x
    cases head
    simp [ih (fun y hy => empty y (by simp [hy]))]

theorem negated (args : Total xs n) (empty : ∀ x ∈ xs, x = .empty)
    (receiver : infer r = [.relation]) (run : Run (.negate (actual r n)) v) :
    wrap v = .relation := by
  have eq := exactZero args empty
  exact normal (by simp [valid,actual,eq,infer,receiver,wrap]) run
#print axioms negated
end WhereExpansion
