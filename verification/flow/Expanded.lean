import Boundary
namespace Expanded
open Observer Boundary

-- A sealed fragment. Only the Token method has a normal-call rule.
-- The nil shortcut is a language construct, never a call to NilClass.
inductive Result where
  | nilValue
  | integer (n : Nat)
  deriving DecidableEq

inductive Finish (nav : Bool) : Tag → Result → Prop where
  | stamp : Finish nav .token (.integer 1)
  | skip : nav = true → Finish nav .nilValue .nilValue

inductive Entry where
  | carry (again : Bool)
  | visit

-- Direct invocation semantics, including inputs not observed at entry.
inductive Returns (nav : Bool) (v : Tag) : Entry → Result → Prop where
  | leaf : Finish nav v r → Returns nav v (.carry false) r
  | visit : Returns nav v (.carry false) r → Returns nav v .visit r
  | recurse : Returns nav v .visit inner → Finish nav v r →
      Returns nav v (.carry true) r

theorem normal {nav v entry r} (h : Returns nav v entry r) : Finish nav v r := by
  induction h with
  | leaf f => exact f
  | visit _ ih => exact ih
  | recurse _ f _ => exact f

theorem acceptsAll {nav v} (e : Entry) :
    (∃ r, Returns nav v e r) ↔ (sends nav v → v = .token) := by
  constructor
  · rintro ⟨r,h⟩ sent
    cases normal h with
    | stamp => rfl
    | skip yes => exact False.elim (sent ⟨yes,rfl⟩)
  · intro safe
    have f : ∃ r, Finish nav v r := by
      by_cases h : nav = true ∧ v = .nilValue
      · obtain ⟨yes,rfl⟩ := h
        exact ⟨_, .skip yes⟩
      · have eq := safe h
        subst v
        exact ⟨_, .stamp⟩
    obtain ⟨r,h⟩ := f
    cases e with
    | visit => exact ⟨_, .visit (.leaf h)⟩
    | carry again =>
      cases again with
      | false => exact ⟨_, .leaf h⟩
      | true => exact ⟨_, .recurse (.visit (.leaf h)) h⟩

def expected (v : Tag) : Result :=
  if v = .nilValue then .nilValue else .integer 1

theorem functional {nav v e r} (h : Returns nav v e r) : r = expected v := by
  cases normal h <;> rfl

theorem expandedSafe (seed : Tag → Bool → Prop) (nav : Bool)
    (safe : SafeInputs nav (closure seed .carry))
    (slot : GuardedProjection.Slot) (v : Tag) (admitted : closure seed slot v)
    (e : Entry) :
    Returns nav v e (expected v) ∧ ∀ r, Returns nav v e r → r = expected v := by
  obtain ⟨r,h⟩ := (acceptsAll e).mpr (safe v admitted)
  exact ⟨functional h ▸ h, fun _ run => functional run⟩

-- This conclusion is about the exact template, with ordinary lookup,
-- the literal-returning stamp body and no intervening effects.
theorem nullableVisit (v : Tag) (arg : v = .nilValue ∨ v = .token) :
    Returns true v .visit (expected v) ∧
    ∀ r, Returns true v .visit r → r = expected v := by
  apply expandedSafe bypass true split.1 .visit v
  rcases arg with rfl | rfl
  · exact ⟨false, .entry (.inr ⟨rfl,rfl⟩)⟩
  · exact ⟨true, .entry (.inl ⟨rfl,rfl⟩)⟩

example : ¬ ∃ r, Returns false .nilValue .visit r := by
  intro h
  have bad := (acceptsAll _).mp h (fun h => by cases h.1)
  cases bad

#print axioms expandedSafe
#print axioms nullableVisit
end Expanded
