/-
A private forwarding cycle with a control argument. The premise is a
complete entry relation. The checker forgets the correlation at the
method boundary and checks every payload at the guarded call. This is
a model of that check, not a completeness claim about Ruby dispatch.
-/
namespace GuardedProjection

variable {Value : Type} (seed : Value → Bool → Prop)

inductive Slot where
  | carry | visit

inductive Reach : Slot → Value → Bool → Prop where
  | entry {v b} : seed v b → Reach .carry v b
  | branch {v} : Reach .carry v true → Reach .visit v false
  | back {v} : Reach .visit v false → Reach .carry v false

def input (s : Slot) (v : Value) := ∃ b, Reach seed s v b

theorem origin {s v b} (h : Reach seed s v b) :
    match s with
    | .carry => seed v b ∨ (b = false ∧ seed v true)
    | .visit => seed v true := by
  induction h with
  | entry src => exact Or.inl src
  | branch _ ih =>
    change seed _ true ∨ (true = false ∧ _) at ih
    rcases ih with src | ⟨contra, _⟩
    · exact src
    · contradiction
  | back _ ih => exact Or.inr ⟨rfl, ih⟩

theorem visit_iff (v : Value) : input seed .visit v ↔ seed v true := by
  constructor
  · rintro ⟨_, h⟩
    exact origin seed h
  · exact fun src => ⟨false, .branch (.entry src)⟩

-- Necessary and sufficient for the exact input sets to pass the
-- context-insensitive transfer, independently of the payload domain.
theorem projection_iff :
    (∀ v, input seed .carry v → input seed .visit v) ↔
    (∀ v, seed v false → seed v true) := by
  constructor
  · intro closed v src
    exact (visit_iff seed v).mp (closed v ⟨false, .entry src⟩)
  · rintro cover v ⟨b, h⟩
    apply (visit_iff seed v).mpr
    have h' : seed v b ∨ (b = false ∧ seed v true) := origin seed h
    rcases h' with src | ⟨_, src⟩
    · cases b with
      | true => exact src
      | false => exact cover v src
    · exact src

theorem no_exact_pair {v : Value} (bypass : seed v false) (absent : ¬seed v true)
    (out : Slot → Value → Prop)
    (exactInputs : ∀ s x, out s x ↔ input seed s x)
    (passes : ∀ x, out .carry x → out .visit x) : False := by
  apply absent
  apply (projection_iff seed).mp _ v bypass
  exact fun x h => (exactInputs .visit x).mp (passes x ((exactInputs .carry x).mpr h))

#print axioms projection_iff
#print axioms no_exact_pair
end GuardedProjection
