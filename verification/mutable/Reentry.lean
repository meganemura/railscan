import Prior

namespace Mutable.Interval
open Observer

-- Repeated arbitrary edits before argument completion are allowed here.
-- The receiver itself and the subsequent ordinary overwrite are fixed.
theorem anyPrior (initial : List Tag) (edits : List Edit) (xs : List Origin) :
    applyEdit (batch edits initial) (.replace xs) = xs.map tag := by
  simp [applyEdit,span,Sigfactory.ArrayGap.splice]

-- The exact suffix criterion, with no assumptions on earlier writes.
theorem preserveTail (p : Path) :
    (∀ x ∈ after p, x = Tag.token) ↔
      (∀ x ∈ p.values, x = Origin.fresh true) ∧
      ∀ x ∈ (before p).drop p.width, x = Tag.token := by
  have h := congrArg (fun b => b = true) (suffix p)
  simpa [clean,List.all_eq_true,nominal] using h

theorem pushes (n : Nat) (a : List Tag) :
    batch (List.replicate n (.push .outside)) a =
      a ++ List.replicate n Tag.external := by
  induction n generalizing a with
  | zero => simp [batch]
  | succ n ih =>
    rw [List.replicate_succ,batch,ih]
    simp [applyEdit,span,Sigfactory.ArrayGap.splice,tag,List.replicate_succ]

-- Even for a fixed initial singleton, no static width suffices.
theorem unbounded (width : Nat) :
    Tag.external ∈ after ⟨[.token],List.replicate (width+1) (.push .outside),
      width,[.fresh true]⟩ := by
  simp only [after,before,pushes,applyEdit,span,Sigfactory.ArrayGap.splice]
  cases width with
  | zero => decide +kernel
  | succ n =>
    simp only [Nat.zero_add,List.drop_succ_cons,List.singleton_append]
    simp [List.drop_replicate]
    right; omega

-- Even clearing every old element cannot remove a later reentrant write.
theorem late (a : List Tag) :
    Tag.external ∈ applyEdit (applyEdit a (.replace [.fresh true])) (.push .outside) := by
  simp [applyEdit,span,Sigfactory.ArrayGap.splice,tag]

#print axioms preserveTail
#print axioms unbounded
end Mutable.Interval
