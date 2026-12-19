import VoteStages
import VoteReason
open VoteSite VoteStages VoteReadback VoteDispatch StoryFinder
namespace VoteFlag

def flag (ops : List VoteReason.Change) : InputProof :=
  ⟨true,false,false,true,true,true,ops.foldl VoteReason.update true⟩

theorem delivered {V S : Type} {w : Rules V S} {s t : S} {v : V}
    (key : VoteReason.Checked keys initialReason)
    (changes : VoteReason.Run ops initialReason finalReason)
    (guard : authenticated = true)
    (kept : authenticated = true → userArg = true)
    (finder : StoryFinder.Normal ⟨site.idScalar,site.kept,site.blocked⟩ f)
    (truthy : f ≠ .missing)
    (gone : site.goneMissing = true → f ≠ .many)
    (stable : site.targetStable = true → r = f)
    (sig : selected (qualify site (flag ops)) rows = some types)
    (exec : userArg = true → VoteReason.accepts finalReason = true →
      VoteDispatch.Normal w (bind (args site.isComment r)) s v t) :
    ∃ k, spell k ∈ types ∧ w.has t v k := by
  have evidence : Reads (flag ops) userArg (VoteReason.accepts finalReason) :=
    { entered := false
      checked := authenticated
      validated := true
      callback := by simp [flag]
      first := by simp [flag]
      guard := fun _ _ => guard
      final := fun _ => kept
      omitted := by simp [flag]
      validate := fun _ _ => rfl
      last := fun ok _ => VoteReason.checked key changes ok }
  exact compose evidence finder truthy gone stable sig exec

#print axioms delivered
end VoteFlag
