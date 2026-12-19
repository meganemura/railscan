import RaiseTail
import BranchCover
open Body ExitContract BranchCover
namespace VirtualExit

-- Completeness of dynamic lookup is an explicit premise, including inherited targets.
theorem sound {w : World} {cert : Certificate} {sem : String → V → Prop}
    (ok : exactJoin cert = true)
    (permit : w.permits k w.self = true)
    (lookup : body = .node "seq" "" [.node "raise" k [RaiseTail.construct c m msg]] ∨
      ∃ arm ∈ cert.paths, Bound w n body s (admits sem arm)) :
    Bound w n body s (admits sem cert.result) := by
  intro v t h
  rcases lookup with rfl | ⟨arm,member,returns⟩
  · exact False.elim (RaiseTail.single permit c m msg n s v t h)
  · exact covered sem (Bool.and_eq_true_iff.mp ok).1 member (returns v t h)
#print axioms sound
end VirtualExit
