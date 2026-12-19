import Lean.Data.Json

namespace Rebind

-- A model can be truthy while one of its associations is absent.
-- The fallback keeps the old object, not its refined input contract.
variable {Row Parent Item : Type}

structure Path (Row Parent Item : Type) where
  source : Row → Prop
  domain : Row → Prop
  parent : Row → Parent → Prop
  recent : Parent → Option Row → Prop
  pluck : Row → List Item → Prop
  element : Item → Prop
  weaken : ∀ x, source x → domain x
  related : ∀ x p y, source x → parent x p → recent p (some y) → domain y
  column : ∀ x ys, domain x → pluck x ys → ∀ y ∈ ys, element y

variable (p : Path Row Parent Item)

theorem fallback {x a selected} (entry : p.source x)
    (first : p.parent x a) (second : p.recent a selected) :
    p.domain (selected.getD x) := by
  cases selected with
  | none => exact p.weaken x entry
  | some y => exact p.related x a y entry first second

theorem returns {x a selected ys} (entry : p.source x)
    (first : p.parent x a) (second : p.recent a selected)
    (read : p.pluck (selected.getD x) ys) :
    ∀ y ∈ ys, p.element y :=
  p.column _ _ (fallback p entry first second) read

-- The storage codec premise belongs to a persisted, unmodified
-- value. The in-memory value may instead be absent.
inductive Read (valid : Item → Prop) : Bool → Option Item → Prop where
  | stored : valid x → Read valid true (some x)
  | assigned : valid x → Read valid false (some x)
  | missing : Read valid false none

theorem storedOnly {valid : Item → Prop} {x} (h : Read valid true x) :
    ∃ y, x = some y ∧ valid y := by
  cases h with
  | stored ok => exact ⟨_,rfl,ok⟩

theorem nullable {valid : Item → Prop} {x b} (h : Read valid b x) :
    x = none ∨ ∃ y, x = some y ∧ valid y := by
  cases h with
  | stored ok | assigned ok => exact .inr ⟨_,rfl,ok⟩
  | missing => exact .inl rfl

structure Edge where
  owner : String
  first : String
  parent : String
  back : String
  collection : String
  result : String
  needs : List String
  deriving Lean.FromJson

def accept (live : String → Bool) (e : Edge) : Option String :=
  if (!e.needs.isEmpty && e.needs.all live) &&
      (e.first == e.parent ++ "?" && e.back == e.owner ++ "?") &&
      e.collection.endsWith "::ActiveRecord_Associations_CollectionProxy" &&
      (e.result.startsWith "::Array[" && !e.result.contains "untyped")
  then some e.result else none

theorem revisits {live e t} (ok : accept live e = some t) :
    e.back = e.owner ++ "?" ∧ ∀ d ∈ e.needs, live d = true := by
  unfold accept at ok
  split at ok
  · rename_i h
    simp only [Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at h
    exact ⟨h.1.1.2.2,h.1.1.1.2⟩
  · contradiction

#print axioms returns
#print axioms storedOnly
#print axioms nullable
#print axioms revisits
end Rebind

open Lean Rebind
def main (args : List String) : IO Unit := do
  let file :: lost := args | throw (IO.userError "edge list required")
  let raw ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  let edges ← IO.ofExcept (fromJson? (α := List Edge) raw)
  IO.println (toJson (edges.map (accept (fun k => !lost.contains k)))).compress
