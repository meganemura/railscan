import Std
namespace DelegateJoin

-- Model classes are arbitrary, and a missing constructor denotes raise-only.
inductive Build (model : α → Option β) : α → β → Prop where
  | single : model c = some t → Build model c t

theorem join {classes : List α} {model : α → Option β} (ok : Build model c t) (member : c ∈ classes) :
    t ∈ classes.filterMap model := by
  cases ok with
  | single eq => exact List.mem_filterMap.mpr ⟨_,member,eq⟩

theorem absent (h : model c = none) : ¬ Build model c t := by
  intro ok
  cases ok with
  | single eq => simp [h] at eq

-- Object identity can change on dup. A successful tap returns its receiver
-- even if the block computed an unrelated value.
inductive CopyTap : Option (α × Nat) → Option (α × Nat) → Prop where
  | copied : i ≠ j → CopyTap (some (k,i)) (some (k,j))
  | missing : CopyTap none none

def fits (types : List α) : Option (α × Nat) → Prop
  | none => True
  | some (k,_) => k ∈ types

theorem copy (h : CopyTap x y) (input : fits types x) : fits types y := by
  cases h <;> exact input

example : ¬ Build (fun _ : Bool => (none : Option Nat)) true 1 :=
  absent rfl
#print axioms join
#print axioms absent
#print axioms copy
end DelegateJoin
