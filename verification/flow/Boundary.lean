import GuardedProjection
import Observer

namespace Boundary
open GuardedProjection Observer

-- A type summary for all reached inputs is distinct from a type
-- accepted by a body for every value admitted by an exported RBS.
variable (seed : Tag → Bool → Prop)

def PairOK (out : Slot → Tag → Prop) :=
  (∀ s v, input seed s v → out s v) ∧
  (∀ v, out .carry v → out .visit v) ∧
  (∀ v, out .visit v → out .carry v)

def closure (_ : Slot) (v : Tag) := input seed .carry v

theorem least :
    PairOK seed (closure seed) ∧
    ∀ out, PairOK seed out → ∀ s v, closure seed s v → out s v := by
  constructor
  · refine ⟨?_, fun _ h => h, fun _ h => h⟩
    intro s v h
    cases s with
    | carry => exact h
    | visit => exact ⟨true, .entry ((visit_iff seed v).mp h)⟩
  · intro out ok s v h
    have c := ok.1 .carry v h
    cases s with
    | carry => exact c
    | visit => exact ok.2.1 v c

def sends (nav : Bool) (v : Tag) := ¬ (nav = true ∧ v = .nilValue)
def SafeInputs (nav : Bool) (accepts : Tag → Prop) :=
  ∀ v, accepts v → sends nav v → v = .token

-- For this fragment every entered carry returns from its prefix:
-- visit calls carry with false, and the inner observer is assumed
-- normally returning. This lemma concerns receiver types, not effects.
theorem callerSafe (nav : Bool) :
    SafeInputs nav (closure seed .carry) ↔
    ∀ v b, seed v b → sends nav v → v = .token := by
  constructor
  · exact fun h v b src => h v ⟨b, .entry src⟩
  · rintro h v ⟨b, reach⟩ sent
    have source : seed v b ∨ (b = false ∧ seed v true) := origin seed reach
    rcases source with src | ⟨_,src⟩
    · exact h v b src sent
    · exact h v true src sent

-- Any summary satisfying both transfers must include every bypass.
-- No enlargement repairs a reachable foreign send.
theorem impossible {nav v b} (source : seed v b) (sent : sends nav v) (bad : v ≠ .token)
    (out) (ok : PairOK seed out) : ¬ SafeInputs nav (out .carry) :=
  fun h => bad (h v (ok.1 .carry v ⟨b,.entry source⟩) sent)

def bypass (v : Tag) (b : Bool) :=
  (v = .token ∧ b = true) ∨ (v = .nilValue ∧ b = false)

theorem split :
    SafeInputs true (closure bypass .carry) ∧
    ¬ PairOK bypass (input bypass) ∧
    (∀ out, PairOK bypass out → out .visit .nilValue) ∧
    ¬ input bypass .visit .nilValue := by
  have nilEntry : bypass .nilValue false := .inr ⟨rfl,rfl⟩
  have absent : ¬ input bypass .visit .nilValue := by
    intro h
    have src := (visit_iff bypass _).mp h
    rcases src with ⟨h,_⟩ | ⟨_,h⟩ <;> cases h
  refine ⟨(callerSafe bypass true).mpr ?_, ?_, ?_, absent⟩
  · intro v b h sent
    rcases h with ⟨h,_⟩ | ⟨h,_⟩
    · exact h
    · exact False.elim (sent ⟨rfl,h⟩)
  · intro ok
    exact absent (ok.2.1 _ ⟨false,.entry nilEntry⟩)
  · exact fun out ok => ok.2.1 _ (ok.1 _ _ ⟨false,.entry nilEntry⟩)

#print axioms least
#print axioms callerSafe
#print axioms split
end Boundary

namespace Boundary
open Observer
-- Coverage of all observed sends by the independent entry relation
-- suffices for safety. Existence prevents vacuous acceptance on loops.
theorem project {seed : Tag → Bool → Prop} {nav roots prog p sites}
    (safe : SafeInputs nav (closure seed .carry))
    (checked : Flow.check (Sequence.compile roots prog) p = true)
    (someSend : ∃ s ∈ sites, Sent roots prog s)
    (covered : ∀ s ∈ sites, Sent roots prog s →
      s.safeNav = nav ∧ ∃ b, seed s.value b) :
    classify p sites = .tokenOnly := by
  apply (exactVerdict checked sites).mpr
  refine ⟨someSend, ?_⟩
  intro s h sent
  obtain ⟨same,b,src⟩ := covered s h sent
  apply (callerSafe seed nav).mp safe _ b src
  intro bad
  exact sent.2.2 ⟨same.trans bad.1,bad.2⟩

-- A widened visit declaration could promise behavior on nil that
-- its precise entry set never demands. Keep this obligation explicit.
def supported (v : Tag) := v = .token
example : (∀ v, GuardedProjection.input bypass .visit v → supported v) ∧
    ¬ (∀ v, closure bypass .visit v → supported v) := by
  constructor
  · intro v h
    rcases (GuardedProjection.visit_iff bypass v).mp h with ⟨eq,_⟩ | ⟨_,h⟩
    · exact eq
    · cases h
  · intro h
    have bad := h .nilValue ⟨false,.entry (.inr ⟨rfl,rfl⟩)⟩
    cases bad

#print axioms project
end Boundary
