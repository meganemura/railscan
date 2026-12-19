import Lean.Data.Json
namespace Attributes

-- The block and initial state are held fixed in a call. Normal results include
-- final states. Rejected parameters have no normal transition.
variable {Param HashArg Context Result : Type}
theorem carries (normalize : Param → Option HashArg)
    (params : Context → Param → Result → Prop)
    (hash : Context → HashArg → Result → Prop)
    (spec : Context → Result → Prop)
    (bridge : ∀ c p r, params c p r → ∃ h, normalize p = some h ∧ hash c h r)
    (original : ∀ c h r, hash c h r → spec c r)
    (run : params c p r) : spec c r ∧ normalize p ≠ none := by
  obtain ⟨h,eq,ok⟩ := bridge _ _ _ run
  exact ⟨original _ _ _ ok,by simp [eq]⟩

structure Row where
  before : List String
  after : List String
  expected : String
  deriving Lean.FromJson

def valid (r : Row) := !r.before.isEmpty && r.after == r.before ++ [r.expected]

theorem preserved (h : valid r = true) :
    (∀ (i : Nat) (x : String), r.before[i]? = some x → r.after[i]? = some x) ∧
    r.after[r.before.length]? = some r.expected := by
  simp only [valid,Bool.and_eq_true,beq_iff_eq] at h
  rw [h.2]
  constructor
  · intro i x hx
    rw [List.getElem?_append_left (List.getElem?_eq_some_iff.mp hx).choose]
    exact hx
  · simp

theorem batch {rows : List Row} {r : Row} (checked : rows.all valid = true) (mem : r ∈ rows) :
    r.after[r.before.length]? = some r.expected :=
  (preserved (List.all_eq_true.mp checked r mem)).2
#print axioms carries
#print axioms preserved
#print axioms batch
end Attributes

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Attributes.Row))
  IO.println (Lean.toJson (rs.map Attributes.valid)).compress
