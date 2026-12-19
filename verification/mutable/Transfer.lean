import Repeat
import Missing

namespace Mutable.Transfer
open Observer Flow

-- Three stable definition identities for the closed fixture.
-- Ticket: stamp -> mark (0). Feed: stamp (1), mark (2) already exist.
def site : Tag → Site
  | .token => ⟨[("stamp",some 0)],[("mark",some 0)],"stamp",true⟩
  | .external => ⟨[("stamp",some 1),("mark",some 2)],[("stamp",some 1),("mark",some 2)],"stamp",true⟩
  | _ => ⟨[],[],"stamp",true⟩

theorem resolution (x : Tag) :
    Missing.prior (site x) = Missing.later "mark" (site x) ↔ x = .token := by
  cases x <;> decide +kernel

theorem sufficient (x : Tag) :
    Good 0 "stamp" "mark" (site x) ↔ x = .token := by
  cases x <;> decide +kernel

theorem same (xs : List Tag) :
    xs.map (fun x => Missing.prior (site x)) =
      xs.map (fun x => Missing.later "mark" (site x)) ↔
      ∀ x ∈ xs, x = Tag.token := by
  induction xs with
  | nil => simp
  | cons x xs ih => simp only [List.map_cons,List.cons.injEq,resolution,ih,List.forall_mem_cons]

theorem exact (es : List Op) :
    retain es = true ↔ Op.barrier ∉ es ∧ final es ≠ [] ∧
      (final es).map (fun x => Missing.prior (site x)) =
      (final es).map (fun x => Missing.later "mark" (site x)) := by
  rw [same]
  simp [retain,List.all_eq_true,and_assoc]

-- discard invokes the block but ignores the returned reference.
def edits (i k : Nat) :=
  let t := if k = 0 then Delivery.Timing.immediate else if k = 1 then .delayed else .replay
  let p : Delivery.Plan := ⟨i/4,decide (i%4 ≥ 2),decide (i%2 = 1),t,2,true⟩
  if k = 3 then [Op.copy true false] ++ Delivery.producer p ++
    (if p.reset then [.alloc false [.fresh true]] else []) ++ Delivery.fixup p.pop
  else Delivery.ops p

#print axioms exact
end Mutable.Transfer
