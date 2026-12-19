import Delivery
namespace Mutable.Delivery
open Observer

-- The required plan list must come from the independently closed set
-- of possible receivers. Never use only the alternatives seen at runtime.
abbrev Row := Plan × Report

def inventory (closed : Bool) (required : List Plan) (rows : List Row) :=
  !required.isEmpty && decide (required = rows.map Prod.fst) &&
    rows.all (fun (p,r) => validate closed p r && r.keep)

theorem allReceivers {closed required rows} (ok : inventory closed required rows = true)
    {p} (possible : p ∈ required) :
    closed = true ∧ final (ops p) ≠ [] ∧ ∀ x ∈ final (ops p), x = Tag.token := by
  obtain ⟨head,valid⟩ := Bool.and_eq_true_iff.mp ok
  rw [of_decide_eq_true (Bool.and_eq_true_iff.mp head).2] at possible
  obtain ⟨⟨q,r⟩,member,rfl⟩ := List.mem_map.mp possible
  obtain ⟨yes,keep⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp valid _ member)
  obtain ⟨c,_,nonempty,all⟩ := accepted yes keep
  obtain ⟨_,_,_,_,_,observed,_⟩ := of_decide_eq_true (Bool.and_eq_true_iff.mp yes).2
  exact ⟨c,observed ▸ nonempty,observed ▸ all⟩

def family (row : Nat) : List Plan :=
  [Timing.immediate,.delayed,.replay].flatMap fun t =>
    [1,2,3].flatMap fun n => [true,false].map fun unwrap =>
      ⟨row/4,decide (row%4 ≥ 2),decide (row%2 = 1),t,n,unwrap⟩

def trial (row : Nat) (reports : List Report) (claimed : Bool) :=
  let required := family row
  let rows := required.zip reports
  decide (row < 48 ∧ reports.length = required.length) &&
    rows.all (fun (p,r) => validate true p r) &&
    decide (inventory true required rows = claimed) &&
    !inventory false required rows &&
    !inventory true required rows.tail &&
    !inventory true required rows.reverse

#print axioms allReceivers
end Mutable.Delivery
