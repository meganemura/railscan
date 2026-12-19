/-
Track an exact number of final pushes and a may-bit per element.
Lists are newest first; true means foreign. The unknown earlier part
is described by one may-bit. A transfer must account for every external
write and keep aliases synchronized before this lemma applies.
-/
namespace ArraySuffix

def Clean : List Bool → Prop
  | [] => True
  | x :: xs => x = false ∧ Clean xs

inductive Covers (prior : Bool) : List Bool → List Bool → Prop where
  | base {xs} : (prior = false → Clean xs) → Covers prior [] xs
  | push {t xs u v} : Covers prior t xs → (u = false → v = false) →
      Covers prior (u :: t) (v :: xs)

variable {prior : Bool} {t xs : List Bool}

theorem safe (h : Covers prior t xs) (p : prior = false) (e : Clean t) : Clean xs := by
  induction h with
  | base ok => exact ok p
  | push _ ok ih =>
    exact And.intro (ok e.1) (ih e.2)

theorem pop (h : Covers prior t xs) : Covers prior t.tail xs.tail := by
  cases h with
  | base ok =>
    apply Covers.base
    intro clear
    cases xs with
    | nil => exact True.intro
    | cons _ _ => exact (ok clear).2
  | push before _ => exact before

-- Forget every position. This permits arbitrary rearrangement and
-- deletion, but does not permit insertion of an unaccounted value.
theorem forget {ys : List Bool} {unknown : Bool} (h : Covers prior t xs)
    (effect : Clean xs → Clean ys)
    (retain : unknown = false → prior = false ∧ Clean t) :
    Covers unknown [] ys :=
  .base (fun clear => effect (safe h (retain clear).1 (retain clear).2))

theorem reordered : ¬ Clean ([false, true].tail) := by
  intro ok
  have eq : true = false := ok.1
  contradiction

#print axioms safe
#print axioms pop
#print axioms forget
end ArraySuffix
