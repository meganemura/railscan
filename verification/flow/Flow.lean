import Minimality
namespace Flow

-- The flag is part of the slot. False tags denote Token and true tags
-- denote an arbitrary outsider (including an unknown external value).
abbrev Slot := Fin 3
def carry (again : Bool) : Slot := if again then 0 else 2
def visit : Slot := 1
abbrev Input := List (Bool × Bool)
def seed (xs : Input) (s : Slot) (v : Bool) : Prop :=
  ∃ a : Bool, (a,v) ∈ xs ∧ s = carry a
def edge (s t : Slot) : Prop :=
  (s = visit ∧ t = carry true) ∨ (s = carry false ∧ t = visit)

-- Independent rules for invocation, with no fuel limit.
inductive Call (xs : Input) : Slot → Bool → Prop where
  | enter : (a,v) ∈ xs → Call xs (carry a) v
  | take : Call xs (carry true) v → Call xs visit v
  | recur : Call xs visit v → Call xs (carry false) v

theorem paths {xs s v} :
    Call xs s v ↔ FormalOrigins.Reaches (seed xs) edge s v := by
  constructor
  · intro h
    induction h with
    | enter h => exact .source ⟨_, h, rfl⟩
    | take _ ih => exact .forward (.inl ⟨rfl,rfl⟩) ih
    | recur _ ih => exact .forward (.inr ⟨rfl,rfl⟩) ih
  · intro h
    induction h with
    | source h =>
      obtain ⟨a, input, rfl⟩ := h
      exact .enter input
    | forward dep _ ih =>
      rcases dep with ⟨rfl,rfl⟩ | ⟨rfl,rfl⟩
      · exact .take ih
      · exact .recur ih

-- Rank zero means absent. Positive rank bounds the length of support.
abbrev Table := Slot → Bool → Nat
def present (t : Table) (s : Slot) (v : Bool) := t s v ≠ 0
def Valid (xs : Input) (t : Table) : Prop :=
  (∀ s v, seed xs s v → present t s v) ∧
  (∀ s p v, edge s p → present t p v → present t s v) ∧
  (∀ s v, present t s v → seed xs s v ∨
    ∃ p, edge s p ∧ present t p v ∧ t p v < t s v)

set_option synthInstance.maxSize 4096 in
instance (xs t) : Decidable (Valid xs t) := by
  unfold Valid seed edge present
  infer_instance

theorem exactTable {xs t} (ok : Valid xs t) (s v) : present t s v ↔ Call xs s v := by
  have cert : FormalOrigins.Check (seed xs) edge (fun _ => True) (present t) t :=
    ⟨fun _ _ _ _ => trivial, fun i j _ => ok.1 i j,
     fun i j k _ => ok.2.1 i j k, fun i j _ => ok.2.2 i j⟩
  exact (FormalOrigins.exact_origin cert trivial).trans paths.symm

-- The send occurs in both carry contexts, including after recursion.
def Unique (xs : Input) (t : Table) : Prop :=
  Valid xs t ∧ (∃ a, present t (carry a) false) ∧ ∀ a, ¬ present t (carry a) true
instance (xs t) : Decidable (Unique xs t) := by
  unfold Unique present
  infer_instance

theorem tokenOnly {xs t} (ok : Unique xs t) {a v} (h : Call xs (carry a) v) :
    v = false := by
  cases v with
  | false => rfl
  | true => exact False.elim (ok.2.2 a ((exactTable ok.1 _ _).mpr h))

theorem external {xs t a} (h : (a,true) ∈ xs) : ¬ Unique xs t :=
  fun ok => Bool.noConfusion (tokenOnly ok (.enter h))

#print axioms exactTable
#print axioms external
end Flow
