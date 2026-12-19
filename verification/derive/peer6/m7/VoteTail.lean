import VoteReadback
namespace VoteTail
open VoteDispatch

-- Parametric public API assumptions. Array construction is in the final heap.
structure API (V S : Type) where
  nil : V
  no : V
  array : List V → V
  enqueue : S → V → S → Prop
  create : S → V → S → Prop
  duplicate : S → S → Prop
  record : S → V → Prop
  has : S → V → Tag → Prop
  absent : ∀ t, has t nil .absent
  denied : ∀ t, has t no .denied
  job : ∀ s v t, enqueue s v t → v = no ∨ has t v .job
  found : ∀ s v t, create s v t → record t v
  pack : ∀ t xs, (∀ x ∈ xs, record t x) → has t (array xs) .notifications

variable {V S : Type} (a : API V S)

-- Rescue contributes no element. Only surviving records require frame evidence.
inductive Collect : S → List V → S → Prop
  | done : Collect s [] s
  | skip : a.duplicate s u → Collect u xs t → Collect s xs t
  | keep : a.create s x u → Collect u xs t →
      (a.record u x → a.record t x) → Collect s (x :: xs) t

theorem elements (h : Collect a s xs t) : ∀ x ∈ xs, a.record t x := by
  induction h with
  | done => simp
  | skip _ _ ih => exact ih
  | keep h _ preserve ih =>
    intro v mem
    rcases List.mem_cons.mp mem with rfl | tail
    · exact preserve (a.found _ _ _ h)
    · exact ih v tail

-- Prefix effects overapproximated by arbitrary intermediate heaps.
inductive Comment : S → V → S → Prop
  | unchanged : Comment s a.nil t
  | changed : a.enqueue u v t → Comment s v t

inductive Story : S → V → S → Prop
  | bypass : Story s a.nil t
  | notice : Collect a u xs t → Story s (a.array xs) t

def rules (prior : Input → S → S → Prop) : Rules V S where
  nilValue := a.nil
  prior := prior
  commentCall := Comment a
  storyCall := Story a
  has := a.has
  nilType := a.absent
  commentOk := by
    intro s v t h
    cases h with
    | unchanged => exact ⟨.absent, by decide, a.absent _⟩
    | changed h =>
      rcases a.job _ _ _ h with rfl | j
      · exact ⟨.denied, by decide, a.denied _⟩
      · exact ⟨.job, by decide, j⟩
  storyOk := by
    intro s v t h
    cases h with
    | bypass => exact ⟨.absent, by decide, a.absent _⟩
    | notice h => exact ⟨.notifications, by decide, a.pack _ _ (elements a h)⟩

theorem delivered (ok : supports i arm = true)
    (h : Normal (rules a prior) i s v t) : ∃ k ∈ tags arm, a.has t v k :=
  sound ok h

#print axioms delivered
end VoteTail

namespace VoteTail
open VoteDispatch VoteReadback
variable {V S : Type} (api : API V S)

theorem readback (ok : check rows = true) (member : r ∈ rows) (use : applies r args)
    (run : Normal (rules api prior) (bind args) s v t) :
    ∃ k, spell k ∈ r.result ∧ api.has t v k :=
  everyApplicable ok member use run

-- A nominal record predicate independent of heap contents discharges every frame.
theorem nominal (stable : ∀ x u t, api.record u x → api.record t x)
    (created : api.create s x u) (tail : Collect api u xs t) :
    Collect api s (x :: xs) t :=
  .keep created tail (stable _ _ _)

-- Creation alone cannot certify a state-sensitive predicate at return.
example : ¬ (∀ (p : Bool → Nat → Prop), p false 0 → p true 0) := by
  intro h
  exact Bool.noConfusion (h (fun b _ => b = false) rfl)

#print axioms readback
#print axioms nominal
end VoteTail

namespace VoteTail
open VoteDispatch VoteReadback
variable {V S : Type} (api : API V S)

-- Story explicitly disables counters. No callback postconditions are needed.
theorem initialStory {w : Rules V S}
    (run : Normal w (bind ⟨some false, none, some true⟩) s v t) :
    v = w.nilValue := by
  cases run with
  | unchanged | disabled => rfl
  | comment _ h | story _ h => contradiction

-- Comment calls create! then recalculates directly, with arbitrary prefix effects.
theorem initialComment (run : Comment api u v t) :
    ∃ k ∈ tags .comment, api.has t v k :=
  (rules api (fun _ _ _ => True)).commentOk u v t run

#print axioms initialStory
#print axioms initialComment
end VoteTail
