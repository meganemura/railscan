import Std
namespace SearchFlow

-- Parametric in record identity and the API contracts for successful calls.
inductive Query (α : Type) where
  | start (xs : List α)
  | scope (q : Query α) (f : List α → List α)
  | limit (q : Query α) (n : Nat)

def Query.run : Query α → List α
  | .start xs => xs
  | .scope q f => f q.run
  | .limit q n => q.run.take n

def Preserves (p : α → Prop) : Query α → Prop
  | .start xs => ∀ a ∈ xs, p a
  | .scope q f => Preserves p q ∧
      ∀ xs, (∀ a ∈ xs, p a) → ∀ a ∈ f xs, p a
  | .limit q _ => Preserves p q

theorem records (h : Preserves p q) : ∀ a ∈ q.run, p a := by
  induction q with
  | start => exact h
  | scope _ _ ih => exact h.2 _ (ih h.1)
  | limit _ _ ih => exact fun a ha => ih h a (List.mem_of_mem_take ha)

-- The inner call occurs only on the truthy side of the assignment.
inductive Trace (extract : String → List α) :
    Option String → List String → List α → Prop where
  | absent : Trace extract none [] []
  | empty : Trace extract (some t) [t] []
  | hit : Trace extract (some t) [t] (extract s)

theorem exits {p : α → Prop} {f : String → List α} (h : Trace f t calls out)
    (hf : ∀ s, ∀ a ∈ f s, p a) :
    (∀ arg ∈ calls, t = some arg) ∧ ∀ a ∈ out, p a := by
  cases h with
  | absent | empty => simp
  | @hit _ s => exact ⟨by simp, hf s⟩

#print axioms records
#print axioms exits
end SearchFlow
