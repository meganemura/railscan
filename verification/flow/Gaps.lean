import Inventory
namespace Permit.Inventory

def gaps (inputs listed : List Origin) := inputs.filter (fun o => decide (o ∉ listed))

theorem gapExact {inputs listed : List Origin} (o : Origin) :
    o ∈ gaps inputs listed ↔ o ∈ inputs ∧ o ∉ listed := by
  simp [gaps]

theorem gapReject {owner caller inputs listed rows rbs o}
    (h : o ∈ gaps inputs listed) : check owner caller inputs listed rows rbs = false :=
  noDoubleCut ((gapExact o).mp h).1 ((gapExact o).mp h).2

-- Distinguish absent origins from unresolved reachability even when
-- both veto the same proposal.
theorem unresolved {owner caller inputs listed rows rbs o}
    (h : o ∈ inputs) (unknown : o.reach = Reach.unknown) :
    check owner caller inputs listed rows rbs = false := by
  cases result : check owner caller inputs listed rows rbs with
  | false => rfl
  | true =>
    have ok := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp result).1).2
    have known := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).1).2
    exact False.elim (of_decide_eq_true (List.all_eq_true.mp known o h) unknown)

#print axioms gapReject
#print axioms unresolved
end Permit.Inventory
