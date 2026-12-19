-- Class identity belongs to the boot snapshot. A type bound is a
-- predicate over instances. It cannot identify a particular class.
namespace Factory

variable {ClassId Value Arg : Type}
structure Family (ClassId Value Arg : Type) where
  registered : ClassId → Prop
  classOf : Value → ClassId
  within : Value → Prop
  call : ClassId → Arg → Value → Prop
  creates : ∀ k a v, registered k → call k a v → classOf v = k
  bounded : ∀ v, registered (classOf v) → within v

variable (f : Family ClassId Value Arg)

def Protocol (k : ClassId) : Prop :=
  ∀ a v, f.call k a v → f.within v

theorem project {k} (h : f.registered k) : Protocol f k := by
  intro a v result
  apply f.bounded
  rw [f.creates k a v h result]
  exact h

theorem mismatch {k j a v} (hk : f.registered k) (hj : f.registered j)
    (different : k ≠ j) (produced : f.call k a v) :
    Protocol f k ∧ Protocol f j ∧ f.within v ∧ f.classOf v ≠ j := by
  exact ⟨project f hk,project f hj,project f hk a v produced,
    fun eq => different ((f.creates k a v hk produced).symm.trans eq)⟩

-- A rename needs the same method identity at the selected call. No
-- lookup fact follows from the constructor's result type alone.
theorem preserves {Method : Type} (before after : ClassId → Option Method)
    (target : Method)
    (resolve : ∀ k, f.registered k → before k = some target ∧ after k = some target)
    {k} (h : f.registered k) :
    Protocol f k ∧ before k = after k ∧ before k = some target := by
  obtain ⟨x,y⟩ := resolve k h
  exact ⟨project f h,x.trans y.symm,x⟩

#print axioms project
#print axioms mismatch
#print axioms preserves
end Factory
