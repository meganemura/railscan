import IndependentRaw
import DatedFields
open Body DatedFields
namespace CacheOrigin

-- Snapshot records provenance, not the possibly aliased Struct field.
structure Stored (α : Type) where
  original : V
  observed : V
  providers : List α

inductive Step (build : V → List α → Prop) (equal : V → V → Prop) :
    Option (Stored α) → V → Stored α → Prop
  | cold : build key xs → Step build equal none key ⟨key,key,xs⟩
  | replace : ¬ equal old.observed key → build key xs →
      Step build equal (some old) key ⟨key,key,xs⟩
  | hit : equal old.observed key → Step build equal (some old) key old

def Origin (build : V → List α → Prop) : Option (Stored α) → Prop
  | none => True
  | some recd => build recd.original recd.providers

theorem provenance (prior : Origin build old) (step : Step build eq old key r) :
    Origin build (some r) := by
  cases step with
  | cold h => exact h
  | replace _ h => exact h
  | hit => exact prior

theorem typed {provider : α → Prop} {ctor : Fields → α → Prop}
    (created : ∀ row obj, Record row → ctor row obj → provider obj)
    (complete : ∀ k xs, build k xs → Batch api ctor xs)
    (prior : Origin build old) (step : Step build eq old key r) :
    ∀ obj ∈ r.providers, provider obj :=
  batch created (complete _ _ (provenance prior step))

-- Only a hit requires congruence. On misses even a prior unknown writer
-- does not supply the returned batch, provided the comparison and rebuild
-- obey the stated step relation.
theorem fresh (step : Step build eq old key r)
    (hitOK : ∀ s, old = some s → eq s.observed key → build key s.providers) :
    build key r.providers := by
  cases step with
  | cold h => exact h
  | replace _ h => exact h
  | hit h => exact hitOK _ rfl h

theorem stable (prior : Origin build old)
    (keys : ∀ s, old = some s → s.original = s.observed)
    (compatible : ∀ a b xs, eq a b → build a xs → build b xs)
    (step : Step build eq old key r) : build key r.providers := by
  refine fresh step ?_
  intro s h same
  have same' := keys s h
  subst old
  exact compatible _ _ _ (same' ▸ same : eq s.original key) prior

def exampleBuild (key : V) (xs : List V) := xs = [key]
def stale : Stored V := ⟨.null,.bool false,[.null]⟩

example : Origin exampleBuild (some stale) ∧
    Step exampleBuild Eq (some stale) (.bool false) stale ∧
    ¬ exampleBuild (.bool false) stale.providers := by
  exact ⟨rfl,.hit rfl,by simp [exampleBuild,stale]⟩

#print axioms typed
#print axioms stable

-- Freshness of the entire pair is not required for the first binding.
-- A write to the first component still needs a fresh input proof.
theorem rawAfterComparison {p : V → Prop}
    (before : p raw) (same : after = raw)
    (permit : w.permits ("slots:" ++ site) w.self = true)
    (reached : (unpack w site IndependentRaw.slots (.array [after,dbAfter])).run s = (.ok value,t)) :
    p (read t.locals "raw") :=
  IndependentRaw.nextCall permit p (same.symm ▸ before) reached

theorem missTyped {provider : α → Prop} {ctor : Fields → α → Prop}
    (created : ∀ row obj, Record row → ctor row obj → provider obj)
    (complete : ∀ k xs, build k xs → Batch api ctor xs)
    (step : Step build eq old key r)
    (miss : ∀ s, old = some s → ¬ eq s.observed key) :
    ∀ obj ∈ r.providers, provider obj :=
  batch created (complete _ _ (fresh step fun s h eq => False.elim (miss s h eq)))
#print axioms rawAfterComparison
#print axioms missTyped
end CacheOrigin
