import SharedWriter
namespace BoundedView
inductive Value where
  | absent | array (xs : List String) | set (xs : List String) | other

def Input : Value → Prop
  | .other => False
  | _ => True

def Output : Value → Prop
  | .set _ | .array _ => True
  | _ => False

def fallback (v : Value) (defaults : List String) :=
  match v with
  | .absent => Value.set defaults
  | x => x

def access (_ : Nat) := Input

theorem reads {v : Value} (h : SharedWriter.Trace access .absent v)
    (defaults : List String) : Input v ∧ Output (fallback v defaults) := by
  have hv : Input v :=
    (SharedWriter.safe_iff (read := access) (write := access) (initial := .absent)).mpr
      ⟨fun _ => True.intro, fun _ _ ok _ => ok⟩ _ h 0
  exact ⟨hv,by cases v <;> first | trivial | contradiction⟩

theorem returns {v x : Value} {sub : Value → Prop} (caller : Nat)
    (h : SharedWriter.Trace access .absent v)
    (constraint : ∀ y, sub y → Input y) (argument : sub x) :
    sub x ∧ SharedWriter.Trace access .absent x ∧ SharedWriter.valid access x :=
  SharedWriter.bounded (read := access) (write := access) (initial := .absent) (who := caller) (fun _ => True.intro)
    (fun _ _ ok _ => ok) constraint argument h

example : SharedWriter.Trace access .absent (.array []) ∧
    fallback (.array []) ["tag"] ≠ .set ["tag"] := by
  exact ⟨.put (side := 0) .start True.intro,by intro h; cases h⟩
#print axioms reads
#print axioms returns
end BoundedView
