import Mutation

namespace Mutable
open Observer Sigfactory.EachSuffix

-- Several writes can happen in one predicate, including writes hidden
-- in argument evaluations. Process them in evaluation order.
def batch : List Edit → List Tag → List Tag
  | [], a => a
  | e :: es, a => batch es (applyEdit a e)

def effects : List Edit → List Tag → List Tag
  | [], _ => []
  | e :: es, a => added a.length e ++ effects es (applyEdit a e)

theorem batchBound {es a v} (h : v ∈ batch es a) :
    v ∈ a ∨ v ∈ effects es a := by
  induction es generalizing a with
  | nil => exact .inl h
  | cons e es ih =>
    rcases ih (a := applyEdit a e) h with now | later
    · rcases editBound now with old | new
      · exact .inl old
      · exact .inr (List.mem_append_left _ new)
    · exact .inr (List.mem_append_right _ later)

-- State before a yield, with accumulated write origins. A history
-- contains a gap marker even if that slot is subsequently removed.
inductive Cursor (initial : List Tag) : Nat → List Tag → List Tag → Prop where
  | first : Cursor initial 0 initial []
  | next : Cursor initial i a prior → a[i]? = some held →
      Cursor initial (i+1) (batch es a) (prior ++ effects es a)

theorem storage {initial i a prior} (h : Cursor initial i a prior) :
    ∀ v ∈ a, v ∈ initial ∨ v ∈ prior := by
  induction h with
  | first => exact fun _ h => .inl h
  | next _ _ ih =>
    intro v hv
    rcases batchBound hv with earlier | current
    · rcases ih v earlier with old | written
      · exact .inl old
      · exact .inr (List.mem_append_left _ written)
    · exact .inr (List.mem_append_right _ current)

-- The supplied value and a find hit retain the pre-predicate object.
-- Each returns the final array. Select re-reads with nil on absence.
theorem observations {initial i a prior held} (h : Cursor initial i a prior)
    (here : a[i]? = some held) (es : List Edit) :
    (held ∈ initial ∨ held ∈ prior) ∧
    (∀ v ∈ batch es a, v ∈ initial ∨ v ∈ prior ∨ v ∈ effects es a) ∧
    (let z := (batch es a)[i]?
     z.getD Tag.nilValue ∈ initial ∨ z.getD Tag.nilValue ∈ prior ∨
     z.getD Tag.nilValue ∈ effects es a ∨ z = none) := by
  have post : ∀ v ∈ batch es a, v ∈ initial ∨ v ∈ prior ∨ v ∈ effects es a := by
    intro v hv
    rcases batchBound hv with before | written
    · rcases storage h v before with old | prev
      · exact .inl old
      · exact .inr (.inl prev)
    · exact .inr (.inr written)
  refine ⟨storage h held (List.mem_of_getElem? here), post, ?_⟩
  dsimp only
  cases eq : (batch es a)[i]? with
  | none => exact .inr (.inr (.inr rfl))
  | some v =>
    rcases post v (List.mem_of_getElem? eq) with old | prev | written
    · exact .inl old
    · exact .inr (.inl prev)
    · exact .inr (.inr (.inl written))

-- A suffix-sensitive rule can retain a yield type even when the
-- history above includes an incompatible overwrite of a consumed slot.
theorem findHit {paths submitted ops pc i a v}
    (ok : check paths submitted true = true) (path : ops ∈ paths)
    (h : Visit Tag.nilValue (preserves (· = Tag.token))
      (fun xs => xs = final ops) pc i a v) : v = Tag.token := by
  have visit : Visit Tag.nilValue (preserves (· = Tag.token))
      (allFrom (· = Tag.token)) pc i a v := by
    induction h with
    | start eq => exact .start (eq.symm ▸ (safe ok path).2.2)
    | again _ e ih => exact .again ih e
    | advance _ e suffix ih => exact .advance ih e suffix
  exact hitOrigin (fun t => t = Tag.token) visit

-- Same first argument, different selected value. Foreign overwrite,
-- removal (no gap) and gap followed by deletion exercise all channels.
example : (batch [.splice 0 1 [.outside]] [.token])[0]? = some .external := by decide +kernel
example : (batch [.pop 1] [.token])[0]? = none := by decide +kernel
example : batch [.splice 3 1 [.fresh true], .deleteAt 1] [.token] =
    [.token,.nilValue,.token] := by decide +kernel
example : batch [.splice 3 1 [.fresh true], .pop 3] [.token] = [.token] := by decide +kernel

#print axioms observations
#print axioms findHit
end Mutable
