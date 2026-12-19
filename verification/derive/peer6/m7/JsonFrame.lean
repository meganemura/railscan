import RestFrame
namespace JsonFrame
open RestFrame
inductive Val where
  | nil
  | flag (b : Bool)
  | str (s : String)
  | sym (s : String)
  | record (code : Val) (desc : Option Val)
  | other

def compact : Val → Option Val
  | .nil => none
  | v => some v

inductive Bound : Val → Prop where
  | missing : Bound (.record (.str c) none)
  | present : Bound (.record (.str c) (some (.str d)))

inductive Phase where
  | read (code desc : Val)
  | build (text desc : Val)

-- Symbol#to_s in the ordinary dispatch model does not mutate description.
inductive Step (args : List Val) : Phase → Phase → Prop where
  | convert : Step args (.read (.sym c) d) (.build (.str c) d)

inductive Done (args : List Val) : Phase → Val → Prop where
  | pack : Done args (.build c d) (.record c (compact d))

theorem hidden : Hidden Step Done := by
  constructor
  · intro a s t h; cases h; exact .convert
  · intro a s v h; cases h; exact .pack

theorem empty {code d} (typed : d = Val.nil ∨ ∃ s, d = Val.str s) :
    ∀ v, Run Step Done [] (.read (.sym code) d) v → Bound v := by
  intro v r
  cases r with
  | finish h => cases h
  | more h r =>
    cases h
    cases r with
    | more h => cases h
    | finish h =>
      cases h
      rcases typed with rfl | ⟨s,rfl⟩
      · exact .missing
      · exact .present

theorem anyArgs {code d} (typed : d = Val.nil ∨ ∃ s, d = Val.str s) :
    ∀ (A : Val → Prop) args, (∀ v ∈ args, A v) →
      ∀ v, Run Step Done args (.read (.sym code) d) v → Bound v :=
  polymorphic hidden (empty typed)

example : ∃ v, Run Step Done [] (.read (.sym "e") (.flag false)) v ∧ ¬ Bound v := by
  refine ⟨_,.more .convert (.finish .pack),?_⟩
  simp [compact]
  intro h; cases h
#print axioms anyArgs
end JsonFrame
