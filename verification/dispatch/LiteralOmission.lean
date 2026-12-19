-- Import 1524's actual public API model. Both calls install a literal.
-- Only the writer edge differs. No evidence for that edge exists on child.
import Permit
namespace Permit.LiteralOmission

private def base : Path := ⟨"PermitPathController", .literal⟩
private def child : Path := ⟨"OtherWriterController", .literal⟩
private def d : Demand := ⟨"PermitPathController", "known_hash", [base]⟩
private def rows : List Row := [⟨d.owner, d.caller, base, required⟩]
private def model : World Bool where
  fact := fun _ _ p n => n = .setter → p ≠ child
  standard := fun x => x = true
  parameters := fun y => y = true
  send := fun p x y => x = y ∧ (p ≠ child → x = true)
  returns := fun _ _ => True

theorem lostWriter :
    base.write = child.write ∧
    accepts d rows (declaration d) = true ∧
    Facts model rows ∧ Installation model ∧ RailsPermit model ∧
    model.send child false false ∧ model.returns d false ∧
    ¬ model.parameters false ∧ ¬ Covered model d := by
  refine ⟨rfl, by decide +kernel, ?_, ?_, ?_, ⟨rfl, fun h => (h rfl).elim⟩,
    trivial, (by intro h; cases h), ?_⟩
  · intro r hr n _ _
    obtain rfl := List.mem_singleton.mp hr
    change base ≠ child
    decide +kernel
  · intro demand p x y _ eligible call
    exact call.2 (eligible .setter (by decide +kernel) rfl)
  · intro _ _ _ _ hx _ call
    exact call.1.symm.trans hx
  · intro cover
    obtain ⟨p, hp, x, call⟩ := cover false trivial
    have heq : p = base := List.mem_singleton.mp hp
    subst p
    have impossible : false = true := call.1.symm.trans (call.2 (by decide +kernel))
    cases impossible

#print axioms lostWriter
end Permit.LiteralOmission
