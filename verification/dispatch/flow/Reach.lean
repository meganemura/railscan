-- Exactness for grounded Horn rules. The frontend still owes a simulation
-- of Ruby, including coverage of every external entry and dispatch target.
namespace Flow
abbrev Rule := Nat × List Nat
abbrev Proof := List (Nat × Nat)

def has (p : Proof) (x : Nat) := p.any fun a => a.1 == x

def check (rs : List Rule) (p : Proof) : Bool :=
  (rs.all fun r => !(r.2.all (has p)) || has p r.1) &&
  (p.all fun a => rs.any fun r => r.1 == a.1 &&
    r.2.all fun x => p.any fun b => b.1 == x && decide (b.2 < a.2))

inductive Derive (rs : List Rule) : Nat → Prop
  | step (r : Rule) : r ∈ rs → (∀ x ∈ r.2, Derive rs x) → Derive rs r.1

theorem exact (rs : List Rule) (p : Proof) (ok : check rs p = true) (x : Nat) :
    has p x = true ↔ Derive rs x := by
  obtain ⟨closed, supported⟩ := Bool.and_eq_true_iff.mp ok
  constructor
  · have lemma1 : ∀ n a, a ∈ p → a.2 = n → Derive rs a.1 := by
      intro n
      induction n using Nat.strongRecOn with
      | ind n ih =>
        intro a ha h
        obtain ⟨r, hr, good⟩ := List.any_eq_true.mp (List.all_eq_true.mp supported a ha)
        obtain ⟨head, deps⟩ := Bool.and_eq_true_iff.mp good
        rw [← beq_iff_eq.mp head]
        apply Derive.step r hr
        intro v hv
        obtain ⟨b, hb, small⟩ := List.any_eq_true.mp (List.all_eq_true.mp deps v hv)
        obtain ⟨key, lt⟩ := Bool.and_eq_true_iff.mp small
        rw [← beq_iff_eq.mp key]
        exact ih b.2 (h ▸ of_decide_eq_true lt) b hb rfl
    intro yes
    obtain ⟨a, ha, eq⟩ := List.any_eq_true.mp yes
    rw [← beq_iff_eq.mp eq]
    exact lemma1 _ a ha rfl
  · intro h
    induction h with
    | step r hr _ ih =>
      have all := List.all_eq_true.mpr ih
      have rule := List.all_eq_true.mp closed r hr
      simpa [all] using rule
end Flow
