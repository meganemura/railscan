import Simple
open Body
namespace FieldState

-- A text field projected from a designated record. Strings are the
-- post-cast Ruby values. Persistence alone does not imply presence.
structure Record where
  current : Option String
  saved : Option String

inductive Event where
  | assign (value : Option String)
  | save
  | reload

def step (r : Record) : Event → Record
  | .assign v => {r with current := v}
  | .save => if r.current.isSome then {r with saved := r.current} else r
  | .reload => {r with current := r.saved}

def value (r : Record) : V := (r.current.map V.str).getD .null

def projects (w : World) (k : String) (s : State) (r : Record) :=
  w.send k w.self [] s.heap = some (.ok (value r),s.heap)

theorem reader {w k s r} (p : projects w k s r) : Param.contract w k s := by
  intro v h result
  rw [p] at result
  cases result
  cases eq : r.current <;> simp [Param.fits,value,eq]

theorem fromTrace {w k s v post fuel r} (events : List Event)
    (p : projects w k s (events.foldl step r))
    (normal : Allows w fuel (Param.getter k) s (.normal v) post) :
    Param.fits v ∧ post = s := by
  obtain ⟨hv,locals,res⟩ := Param.sound (reader p) normal
  rw [p] at res
  simp at res
  exact ⟨hv,by cases s; cases post; simp_all⟩

theorem dirty (x : String) :
    let r := step ⟨some x,some x⟩ (.assign none)
    r.saved = some x ∧ value r = .null ∧ value (step r .reload) = .str x := by
  exact ⟨rfl,rfl,rfl⟩

-- Explicit predicate dispatch is parameterised by the timestamp presence
-- test. Neither a timestamp nor nil itself is returned.
theorem predicate {w : World} {s post : State} {k v fuel} (present : Bool)
    (p : w.send k w.self [] s.heap = some (.ok (.bool present),s.heap))
    (out : Allows w fuel (Param.getter k) s (.normal v) post) :
    v = .bool present ∧ post = s := by
  obtain ⟨ans,locals⟩ := Simple.delegated out
  rw [p] at ans
  simp at ans
  exact ⟨ans.1.symm,by cases s; cases post; simp_all⟩
end FieldState
#print axioms FieldState.fromTrace
#print axioms FieldState.dirty
#print axioms FieldState.predicate
