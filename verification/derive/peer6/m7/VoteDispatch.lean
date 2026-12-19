namespace VoteDispatch

inductive Tag where
  | absent | job | denied | notifications
  deriving DecidableEq

inductive Arm where
  | off | comment | story | commentAlone | fallback
  deriving DecidableEq

-- Arguments are values after defaults. true for a model means non-nil.
structure Input where
  enabled : Bool
  comment : Bool
  story : Bool
  deriving DecidableEq

def supports (i : Input) : Arm → Bool
  | .off => !i.enabled
  | .comment => i.comment
  | .story => !i.comment
  | .commentAlone => !i.story
  | .fallback => true

def tags : Arm → List Tag
  | .off => [.absent]
  | .comment | .commentAlone => [.absent,.job,.denied]
  | .story => [.absent,.notifications]
  | .fallback => [.absent,.job,.denied,.notifications]

variable {V S : Type}

structure Rules (V S : Type) where
  nilValue : V
  prior : Input → S → S → Prop
  commentCall : S → V → S → Prop
  storyCall : S → V → S → Prop
  has : S → V → Tag → Prop
  nilType : ∀ s, has s nilValue .absent
  commentOk : ∀ s v t, commentCall s v t → ∃ k ∈ tags .comment, has t v k
  storyOk : ∀ s v t, storyCall s v t → ∃ k ∈ tags .story, has t v k

-- The prior segment includes the mandatory id read on comment || story.
inductive Normal (w : Rules V S) (i : Input) : S → V → S → Prop
  | unchanged : w.prior i s t → Normal w i s w.nilValue t
  | disabled : w.prior i s t → i.enabled = false → Normal w i s w.nilValue t
  | comment : w.prior i s u → i.enabled = true → i.comment = true →
      w.commentCall u v t → Normal w i s v t
  | story : w.prior i s u → i.enabled = true → i.comment = false → i.story = true →
      w.storyCall u v t → Normal w i s v t

theorem sound {w : Rules V S} (ok : supports i arm = true) (run : Normal w i s v t) :
    ∃ k ∈ tags arm, w.has t v k := by
  cases run with
  | unchanged _ | disabled _ _ =>
    exact ⟨.absent,by cases arm <;> simp [tags],w.nilType _⟩
  | comment _ he hc h =>
    obtain ⟨k,mem,typed⟩ := w.commentOk _ _ _ h
    refine ⟨k,?_,typed⟩
    cases arm <;> simp_all [tags,supports] <;> grind
  | story _ he hc hs h =>
    obtain ⟨k,mem,typed⟩ := w.storyOk _ _ _ h
    refine ⟨k,?_,typed⟩
    cases arm <;> simp_all [tags,supports] <;> grind

#print axioms sound
end VoteDispatch

namespace VoteDispatch
def spell : Tag → String
  | .absent => "nil"
  | .job => "::HotspotIndexJob"
  | .denied => "false"
  | .notifications => "::Array[::ModNotification]"

def params : Arm → String
  | .off => "?story: (::Story | nil), ?comment: (::Comment | nil), ?reason: (::String | nil), update_counters: false"
  | .comment => "?story: (::Story | nil), comment: ::Comment, ?reason: (::String | nil), ?update_counters: bool"
  | .story => "story: (::Story | nil), ?comment: nil, ?reason: (::String | nil), ?update_counters: bool"
  | .commentAlone => "?story: nil, comment: (::Comment | nil), ?reason: (::String | nil), ?update_counters: bool"
  | .fallback => "?story: (::Story | nil), ?comment: (::Comment | nil), ?reason: (::String | nil), ?update_counters: (bool)"

def sigFor (arm : Arm) : String :=
  "(vote: (::Integer), user: (::User), " ++ params arm ++ ") -> (" ++
    String.intercalate " | " ((tags arm).map spell) ++ ")"
end VoteDispatch

def main : IO Unit := do
  for arm in [VoteDispatch.Arm.off,.comment,.story,.commentAlone,.fallback] do
    IO.println (VoteDispatch.sigFor arm)
