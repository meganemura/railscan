namespace ProviderProbe

structure Observation where
  visible : List String
  effective : Option Nat
  isPublic : Bool

-- Two executions with the same projected facts defeat any positive
-- decision on those facts if even one execution selects another body.
theorem collision {a b : Observation} {approve : List String → Bool}
    (correct : ∀ h : Observation, approve h.visible = true → h.effective = some expected)
    (same : a.visible = b.visible) (different : b.effective ≠ some expected) :
    approve a.visible = false := by
  cases e : approve a.visible with
  | false => rfl
  | true => exact (different (correct b (same ▸ e))).elim

def allows (id : Nat) (hosts : List Observation) :=
  !hosts.isEmpty && hosts.all (fun h => h.isPublic && h.effective == some id)

theorem transfer {id : Nat} {Safe : Prop} (ok : allows id hosts = true) (mem : h ∈ hosts)
    (stable : h.effective = actual) (run : actual = some id → Safe) :
    h.isPublic = true ∧ Safe := by
  obtain ⟨_,all⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨pub,eq⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp all h mem)
  exact ⟨pub,run (stable.symm.trans (beq_iff_eq.mp eq))⟩

#print axioms collision
#print axioms transfer
end ProviderProbe
