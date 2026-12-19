import AccessorCore
open Body Correlated Accessor
namespace Retry

-- Model only the provenance of the stored payload, not the encryption format.
-- Freshly created successors receive a string through the generator's tap.
inductive Stored : Option V → Prop
  | absent : Stored none
  | save {h : Heap} {write : Write} {later : List Write} :
      IsText write.value → (∀ e ∈ later, e.loc ≠ write.loc) →
      Stored (some (((write::later).foldl update h) write.loc))

theorem payload (ok : Stored (some x)) : IsText x := by
  cases ok with
  | save text apart => rw [afterWrite _ _ apart]; exact text

-- Normal paths include nil on missing data, invalid message or expiry.
inductive Decoded : Option V → V → Prop
  | empty : Decoded record .null
  | restored : Decoded (some x) x

theorem decrypted (stored : Stored record) (readBack : Decoded record v) :
    Allowed true v := by
  cases readBack with
  | empty => exact .inr ⟨rfl,rfl⟩
  | restored => exact .inl (payload stored)

-- Without a provenance premise, nil rejection alone is insufficient.
theorem insufficient : ∃ v, v ≠ V.null ∧ ¬ IsText v := by
  exact ⟨.bool false,by simp,by simp [IsText]⟩

theorem resumed (api : Bridge world p l initial snapshot getter setter)
    (stored : Stored record) (readBack : Decoded record v)
    (put : world.send setter (.obj l.objectId) [v] before = some (.ok result,after))
    (get : world.send getter (.obj l.objectId) [] after = some (.ok seen,last))
    (passed : seen ≠ .null) (stable : snapshot last l = snapshot after l)
    (later : List Write) (same : ∀ y ∈ later, y.loc ≠ l) :
    IsText ((later.foldl update (snapshot last)) l) := by
  rw [retained later same,stable,(api.put _ _ _ _ put).2]
  rcases decrypted stored readBack with t|⟨_,nil⟩
  · exact t
  · exact False.elim (passed ((immediate api put get).trans nil))

-- A direct private call consumes the same local as the normal factory result.
theorem forwarded {world : World} {model : V → Prop}
    (factory : ∀ args heap x post, world.send k receiver args heap = some (.ok x,post) → model x)
    (run : world.send k receiver args' heap' = some (.ok v,post'))
    (bindLocal : read locals "successor" = v)
    (same : read atCall "successor" = read locals "successor") :
    model (read atCall "successor") := by
  rw [same,bindLocal]
  exact factory _ _ _ _ run
#print axioms payload
#print axioms decrypted
#print axioms insufficient
#print axioms resumed
#print axioms forwarded
end Retry
