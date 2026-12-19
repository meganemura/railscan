import ConditionalHead
import BranchCover
open Body ExitContract BranchCover
namespace DecodedResponse

variable {c : Certificate} {sem : String → V → Prop} {w : World}

theorem liftBound {p : V → Prop}
    (ok : exactJoin c = true)
    (routes : ∀ v, p v → ∃ arm ∈ c.paths, admits sem arm v)
    (run : Bound w n e s p) :
    Bound w n e s (admits sem c.result) := by
  intro v t h
  obtain ⟨arm, path, mem⟩ := routes v (run v t h)
  exact covered sem (Bool.and_eq_true_iff.mp ok).1 path mem

theorem response (ok : exactJoin c = true)
    (paths : c.paths = [["true"],["nil"]])
    (yes : sem "true" (.bool true)) (noneVal : sem "nil" .null)
    (run : Bound w n e s ConditionalHead.allowed) :
    Bound w n e s (admits sem c.result) := by
  apply liftBound ok _ run
  intro v h
  rw [paths]
  rcases h with h|h
  · subst v
    exact ⟨["true"],by simp,"true",by simp,yes⟩
  · subst v
    exact ⟨["nil"],by simp,"nil",by simp,noneVal⟩

theorem factory {member : Nat → Prop} {klass : V}
    (ok : exactJoin c = true) (paths : c.paths = [[owner]])
    (denotes : ∀ i, member i → sem owner (.obj i))
    (receiver : ∀ recv argv u, (Terminal.inputs w n r args).run s = (.ok (recv,argv),u) →
      recv = klass)
    (ordinary : ∀ argv heap v heap', w.send "new" klass argv heap = some (.ok v,heap') →
      ∃ i, v = .obj i ∧ member i)
    (noEscape : ∀ v t, (Terminal.inputs w n r args).run s ≠ (.error (.ret v),t)) :
    Bound w (n+2) (Terminal.direct "new" r args) s (admits sem c.result) := by
  apply liftBound ok _ (FactoryReturn.instanceBound receiver ordinary noEscape)
  intro v h
  obtain ⟨i,rfl,m⟩ := h
  exact ⟨[owner],by simp [paths],owner,by simp,denotes i m⟩
#print axioms response
#print axioms factory
end DecodedResponse
