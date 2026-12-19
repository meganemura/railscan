import SetupMergeCore
import TokenReturn
namespace SetupReturn
open ClosedInput SetupMerge

structure Semantics (S V : Type) where
  user : S → V → Prop
  construct : List Argument → S → V → S → Prop
  transaction : V → S → S → Prop
  manual : V → S → V → S → Prop

variable {S V : Type} {m : Semantics S V} {c : Contract}

-- The local administrator is the object passed into both effects.
def Before (m : Semantics S V) (xs : List Argument) (s : S) (v : V) (u : S) :=
  ∃ mid, m.construct (merged xs) s v mid ∧ m.transaction v mid u

def Normal (m : Semantics S V) (xs : List Argument) (s : S) (v : V) (t : S) :=
  TokenReturn.Tap (Before m xs) (m.manual v) s v t

structure Premises (m : Semantics S V) (c : Contract) : Prop where
  build : ∀ args s v mid, (∀ a ∈ args, PermitInput.supported c.row.site a) →
    m.construct args s v mid → m.user mid v
  keepTx : ∀ v mid u, m.user mid v → m.transaction v mid u → m.user u v
  keepManual : ∀ v u x t, m.user u v → m.manual v u x t → m.user t v

theorem result (ok : check c = true) (api : Premises m c)
    (args : ∀ a ∈ merged xs, PermitInput.supported c.row.site a)
    (run : Normal m xs s v t) :
    c.result = "::User" ∧ m.user t v := by
  have ty : c.result = "::User" := by
    simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
    exact ok.2
  cases run with
  | normal before block =>
    obtain ⟨mid,alloc,tx⟩ := before
    exact ⟨ty,api.keepManual _ _ _ _ (api.keepTx _ _ _ (api.build _ _ _ _ args alloc) tx) block⟩

theorem both {input : List Argument} (ok : check c = true) (api : Premises m c)
    (entry : xs = PermitInput.fields.map (fun k => Argument.mk k "::String") ∨
      ((∀ a ∈ input, a.key ∈ PermitInput.fields → a.atom = "::String") ∧
       (∀ a ∈ xs, a ∈ input ∧ a.key ∈ PermitInput.fields)))
    (run : Normal m xs s v t) : c.result = "::User" ∧ m.user t v := by
  apply result ok api _ run
  rcases entry with rfl | ⟨form,scope⟩
  · exact literal ok
  · exact mergeOK ok form scope
#print axioms both

-- If the last effect invalidates membership, identity alone is insufficient.
def unstable : Semantics Bool Nat where
  user s _ := s = true
  construct _ _ v mid := v = 1 ∧ mid = true
  transaction _ s t := s = t
  manual _ _ ignored t := ignored = 2 ∧ t = false

theorem lost (xs : List Argument) :
    Normal unstable xs true 1 false ∧ ¬ unstable.user false 1 := by
  constructor
  · exact .normal (u := true) (ignored := 2) ⟨true,⟨rfl,rfl⟩,rfl⟩ ⟨rfl,rfl⟩
  · simp [unstable]
#print axioms lost
end SetupReturn
