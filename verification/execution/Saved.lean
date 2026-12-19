import RecordHeap
open RecordHeap Body
namespace Saved

-- Whether the static environment still exposes this receiver through the
-- non-null interface. The database flag is deliberately separate.
def Sound (exposed : Bool) (r : Row) : Prop :=
  exposed = true → readColumn r ≠ .null

theorem minimal (exposed : Bool) (r : Row) :
    Sound exposed r ↔ exposed = false ∨ r.column ≠ none := by
  cases exposed <;> cases h : r.column <;> simp [Sound,readColumn,h]

theorem afterWrite (r : Row) (x : Option String) (exposed : Bool) :
    Sound exposed (assign r x) ↔ exposed = false ∨ x ≠ none := by
  rw [minimal]; rfl

theorem persistedInsufficient (r : Row) (p : r.persisted = true) :
    ¬ Sound (assign r none).persisted (assign r none) := by
  rw [afterWrite]
  simp [assign,p]

-- The largest subset of persisted receivers that can keep this column
-- contract after a store. This concerns the cast value, not the raw RHS.
def retain (r : Row) := r.persisted && r.column.isSome

theorem greatest (policy : Row → Bool)
    (saved : ∀ r, policy r = true → r.persisted = true)
    (safe : ∀ r, Sound (policy r) r) :
    ∀ r, policy r = true → retain r = true := by
  intro r expose
  have nn := (minimal _ _).mp (safe r)
  cases h : r.column <;> simp_all [retain]

theorem retainSound (r : Row) : Sound (retain r) r := by
  rw [minimal]
  cases h : r.column <;> simp [retain,h]

theorem aliasInvalidation (i j : Nat) (h : Heap) (same : j = i) (x : Option String) :
    let post := put h i (assign (h.objects i) x)
    Sound true (post.objects j) ↔ x ≠ none := by
  simp [minimal,put,same,assign]

theorem actualReader (i : Nat) (h : Heap) (site : String) (st : State) (exposed : Bool) :
    (∀ v post, exposed = true →
      Allows (reader i h site) 4 (readerBody site) st (.normal v) post → v ≠ .null)
      ↔ exposed = false ∨ (h.objects i).column ≠ none := by
  rw [← minimal]
  constructor
  · intro f visible
    exact f _ _ visible (projection i h site st)
  · intro good v post visible run
    rw [(readerValue run).1]
    exact good visible

end Saved
#print axioms Saved.actualReader
#print axioms Saved.greatest
#print axioms Saved.aliasInvalidation
