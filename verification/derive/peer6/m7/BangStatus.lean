namespace BangStatus
-- update! returns true on successful status assignment. A swallowed
-- rollback before assignment leaves nil even when joining a parent.
inductive Normal {DB : Type} (entry pending : DB) : Option Bool → DB → Prop
  | success : Normal entry pending (some true) pending
  | joined : Normal entry pending none pending
  | localAbort : Normal entry pending none entry

theorem result (h : Normal entry pending status finalState) :
    status = some true ∨ status = none := by cases h <;> simp

theorem counterexample :
    Normal false true none true ∧ Normal false true none false ∧
    (none : Option Bool) ≠ some true := ⟨.joined,.localAbort,by decide⟩

-- A wrapper testing truthiness then returning explicit booleans is distinct.
def wrapped (paired : Bool) (s : Option Bool) := paired && s.getD false
example : wrapped true none = false := rfl
#print axioms result
#print axioms counterexample
end BangStatus
