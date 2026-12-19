import MemberBytes

namespace Sigfactory.SourceExits

-- One name, one call shape. Only a known absence permits fallthrough.
-- Barriers include unknown entries, undef, and visibility errors.
inductive Slot where
  | absent
  | barrier
  | hit (arity : Bool) (words : List Word)

def resolve : List Slot → Option (Bool × List Word)
  | [] | .barrier :: _ => none
  | .absent :: rest => resolve rest
  | .hit a ws :: _ => some (a, ws)

-- Independent relational semantics for a successful ordinary send.
inductive Send (arg : Bool) (f : Frame) : List Slot → Value → Prop where
  | direct : runWords f 7 ws [] = some v → Send arg f (.hit arg ws :: rest) v
  | skip : Send arg f rest v → Send arg f (.absent :: rest) v

theorem sendAgreement (arg : Bool) (f : Frame) (chain : List Slot) (v : Value) :
    Send arg f chain v ↔ (resolve chain).bind (fun p => if p.1 = arg then runWords f 7 p.2 [] else none) = some v := by
  induction chain with
  | nil => constructor <;> intro h <;> cases h
  | cons entry rest ih =>
    cases entry with
    | barrier => constructor <;> intro h <;> cases h
    | hit a ws =>
      by_cases ha : a = arg
      case neg =>
        constructor
        · intro h; cases h; exact False.elim (ha rfl)
        · intro h; change (if a = arg then runWords f 7 ws [] else none) = some v at h
          rw [ite_eq_right ha] at h; cases h
      subst a
      constructor
      · intro h; cases h with | direct r => exact (ite_eq_left (rfl : arg = arg)).trans r
      · intro h; exact Send.direct ((ite_eq_left (rfl : arg = arg)).symm.trans h)
    | absent =>
      constructor
      · intro h; cases h with | skip r => exact ih.mp r
      · intro h; exact .skip (ih.mpr h)

theorem dispatchMember {name arg source origin member label words chain}
    (ok : acceptsMember name arg source origin member = true)
    (code : matchesWords name arg source label words = true)
    (lookup : resolve chain = some (arg, words)) (f : Frame) :
    (∃ v, Send arg f chain v) ∧ ∀ v, Send arg f chain v → Satisfies name f arg member v := by
  have run (v : Value) : Send arg f chain v ↔ runWords f 7 words [] = some v := by
    have eq := congrArg (fun o : Option (Bool × List Word) => o.bind (fun p => if p.1 = arg then runWords f 7 p.2 [] else none)) lookup
    have eq := eq.trans (ite_eq_left (rfl : arg = arg) : (if arg = arg then runWords f 7 words [] else none) = _)
    exact (sendAgreement arg f chain v).trans ⟨fun h => eq.symm.trans h, fun h => eq.trans h⟩
  obtain ⟨v, hv⟩ := (memberSound ok f).1
  exact ⟨⟨v, (run v).mpr ((labelAgreement code f v).mp hv)⟩,
    fun w h => machineMember ok code f w ((run w).mp h)⟩

-- After the first hit the rest of the chain need never be inspected.
theorem suffixIrrelevant {front : List Slot} {target}
    (h : resolve front = some target) (tail : List Slot) :
    resolve (front ++ tail) = some target := by
  induction front with
  | nil => cases h
  | cons entry rest ih =>
    cases entry with
    | barrier => cases h
    | absent => exact ih h
    | hit _ _ => exact h

theorem wrongArity (f : Frame) (words : List Word) (rest : List Slot) (v : Value) :
    ¬ Send true f (.hit false words :: rest) v := by
  intro h; cases h

theorem blocked (arg : Bool) (f : Frame) (rest : List Slot) (v : Value) :
    ¬ Send arg f (.barrier :: rest) v := by
  intro h; cases h

theorem shadow (f : Frame) (hne : f.argument ≠ .nilValue) :
    Send true f [.hit true [.push .argument, .leave]] f.argument ∧
    Send true f [.hit true [.push .noneValue, .leave], .hit true [.push .argument, .leave]] .nilValue ∧
    ¬ (∀ T : Value → Prop, T f.argument → T .nilValue) :=
  ⟨.direct rfl, .direct rfl, fun h => hne (h (fun x => f.argument = x) rfl)⟩

#print axioms dispatchMember
#print axioms suffixIrrelevant
#print axioms wrongArity
#print axioms blocked
#print axioms shadow
end Sigfactory.SourceExits
