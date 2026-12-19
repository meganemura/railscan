import Reentry

namespace Mutable.Collector
open Observer

-- The collector block appends and returns its own array. An iterator may
-- immediately use that reference, retain it, or keep the block itself.
-- Here .token denotes a direct String literal under ordinary dispatch.
structure Delivery where
  value : Origin
  uses : List Edit
  leaks : Bool
  deriving DecidableEq

def flatten : List Delivery → List Edit
  | [] => []
  | d::ds => .push d.value :: (d.uses ++ flatten ds)

def parts (ds : List Delivery) := batch (flatten ds) []
def escaped (ds : List Delivery) := ds.any Delivery.leaks

-- Scope ends before arbitrary caller mutation. If the iterator has kept
-- a capability it may append after body_parts returns. Unknown entry
-- points, dispatch or incomplete extraction cannot be certified.
def possible (ds : List Delivery) (later : List Edit) :=
  later = [] ∨ escaped ds = true

def certify (closed : Bool) (ds : List Delivery) :=
  closed && !escaped ds && eligible (parts ds)

theorem stable {closed ds} (ok : certify closed ds = true)
    {later} (can : possible ds later) :
    batch later (parts ds) ≠ [] ∧ ∀ x ∈ batch later (parts ds), x = Tag.token := by
  simp only [certify,eligible,Bool.and_eq_true_iff,Bool.not_eq_true',List.all_eq_true,
    decide_eq_true_eq] at ok
  have e : later = [] := can.resolve_right (by simp [ok.1.2])
  subst later
  exact ⟨by simpa [batch] using ok.2.1,ok.2.2⟩

theorem leakWitness {ds} (leak : escaped ds = true) :
    ∃ later, possible ds later ∧ Tag.external ∈ batch later (parts ds) := by
  exact ⟨[.push .outside],.inr leak,by simp [batch,applyEdit,span,Sigfactory.ArrayGap.splice,tag]⟩

theorem tight (ds : List Delivery) :
    certify true ds = true ↔
      ∀ later, possible ds later → eligible (batch later (parts ds)) = true := by
  constructor
  · intro ok later can
    obtain ⟨ne,values⟩ := stable ok can
    simpa [eligible,ne,List.all_eq_true] using values
  · intro h
    have safe := h [] (.inl rfl)
    cases e : escaped ds with
    | false => simpa [certify,e,batch] using safe
    | true =>
      obtain ⟨later,can,bad⟩ := leakWitness e
      have all := List.all_eq_true.mp (Bool.and_eq_true_iff.mp (h later can)).2
      have wrong := all _ bad
      contradiction

#print axioms tight
end Mutable.Collector
