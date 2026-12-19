import Permit
namespace Permit.Omission

-- A producer and a demand enumerator that both lose the same path.
private def good : Path := ⟨"root", .literal⟩
private def bad : Path := ⟨"child", .external⟩
private def d : Demand := ⟨"C", "m", [good]⟩
private def rows : List Row := [⟨"C", "m", good, required⟩]
private def model : World Bool where
  fact := fun _ _ _ _ => True
  standard := fun x => x = true
  parameters := fun y => y = true
  send := fun p x y => x = y ∧ (p.write = .literal → x = true)
  returns := fun _ _ => True

theorem omission :
    accepts d rows (declaration d) = true ∧
    Facts model rows ∧ Installation model ∧ RailsPermit model ∧
    model.send bad false false ∧ model.returns d false ∧
    ¬ model.parameters false ∧ ¬ Covered model d := by
  refine ⟨by decide +kernel, fun _ _ _ _ => trivial,
    fun _ _ _ _ literal _ call => call.2 literal,
    fun _ _ _ _ standard _ call => call.1.symm.trans standard,
    ⟨rfl, fun h => by cases h⟩, trivial, (by intro h; cases h), ?_⟩
  intro cover
  obtain ⟨p, hp, x, call⟩ := cover false trivial
  have heq : p = good := List.mem_singleton.mp hp
  subst p
  have impossible : false = true := call.1.symm.trans (call.2 rfl)
  cases impossible

#print axioms omission
end Permit.Omission
