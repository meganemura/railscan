namespace ThreadWindow
variable {C : Type}

-- The suffix is the region remaining at the start of this story.
def valid (before rest : List C) (width : Nat) :=
  ∀ i, i < width → ((before ++ rest)[before.length+i]?).isSome = true

theorem exactWidth (before rest : List C) (width : Nat) :
    valid before rest width ↔ width ≤ rest.length := by
  simp [valid]
  constructor
  · intro h; exact Nat.le_of_not_lt (fun lt => Nat.lt_irrefl _ (h _ lt))
  · intro h i hi; omega

def count (story : C → Nat) (key : Nat) (xs : List C) :=
  (xs.filter fun x => story x == key).length

-- SQL counts refer to the full partition. The prefix must not already
-- contain matches, unless an independent suffix bound is available.
theorem unseen {story : C → Nat} (fresh : ∀ x ∈ before, story x ≠ key)
    (rest : List C) : valid before rest (count story key (before ++ rest)) := by
  rw [exactWidth]
  have none : before.filter (fun x => story x == key) = [] := by
    apply List.eq_nil_iff_forall_not_mem.mpr
    intro x h
    simp at h
    exact fresh x h.1 h.2
  simp [count,List.filter_append,none]
  exact List.length_filter_le _ _

theorem terminal (before rest : List C) (width tail : Nat)
    (checked : before.length + width + tail = (before ++ rest).length) :
    valid before rest width := by
  rw [exactWidth]
  simp at checked
  omega

theorem first (ok : valid before rest width) (positive : 0 < width) :
    ((before ++ rest)[before.length]?).isSome = true := by
  simpa using ok 0 positive

theorem peek (ok : valid before rest width) (inside : i < width) :
    (if i + 1 < width then (before ++ rest)[before.length+(i+1)]? else none) =
      none ↔ i + 1 = width := by
  split
  · rename_i h
    have yes := ok (i+1) h
    simp at yes ⊢
    omega
  · simp; omega

#print axioms exactWidth
#print axioms unseen
#print axioms terminal
#print axioms peek
end ThreadWindow

namespace ThreadWindow
variable {C : Type}

def widths (story : C → Nat) (xs : List C) (keys : List Nat) :=
  (keys.map (fun k => count story k xs)).sum

theorem partition (story : C → Nat) (xs : List C) (k : Nat) :
    count story k xs + (xs.filter (fun x => story x != k)).length = xs.length := by
  unfold count
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    by_cases e : story x = k <;> simp [e] <;> omega

theorem disjoint {keys : List Nat} (story : C → Nat) (xs : List C) (unique : keys.Nodup) :
    widths story xs keys ≤ xs.length := by
  induction keys generalizing xs with
  | nil => simp [widths]
  | cons k ks ih =>
    obtain ⟨absent,nd⟩ := List.nodup_cons.mp unique
    let others := xs.filter (fun x => story x != k)
    have eq : widths story xs ks = widths story others ks := by
      unfold widths
      congr 1
      apply List.map_congr_left
      intro v mv
      have diff : v ≠ k := fun h => absent (h ▸ mv)
      unfold count others
      rw [List.filter_filter]
      congr 1
      apply List.filter_congr
      intro x _
      by_cases h : story x = v
      · simp [h,diff]
      · simp [h]
    have smaller := ih others nd
    have split : count story k xs + others.length = xs.length := by
      exact partition story xs k
    change count story k xs + widths story xs ks ≤ xs.length
    omega

theorem atYield {story : C → Nat} {before rest : List C}
    (unique : (k :: keys).Nodup)
    (cursor : before.length ≤ widths story (before ++ rest) keys)
    (window : width ≤ count story k (before ++ rest)) :
    valid before rest width := by
  have h := disjoint story (before ++ rest) unique
  change count story k (before ++ rest) + widths story (before ++ rest) keys ≤ _ at h
  rw [List.length_append] at h
  rw [exactWidth]
  omega

#print axioms atYield
end ThreadWindow

namespace ThreadWindow
variable {C : Type}
inductive Cursor (story : C → Nat) (xs : List C) : List Nat → Nat → Prop where
  | start : Cursor story xs [] 0
  | advance : Cursor story xs ks pos → w ≤ count story k xs →
      Cursor story xs (k::ks) (pos+w)

theorem progress (trace : Cursor story xs ks pos) :
    pos ≤ widths story xs ks := by
  induction trace with
  | start => simp
  | @advance _ _ w k _ hw ih =>
    simp only [widths,List.map_cons,List.sum_cons] at *
    omega

theorem observed {story : C → Nat} {xs : List C}
    (trace : Cursor story xs ks pos) (unique : (k::ks).Nodup)
    (bound : w ≤ count story k xs) (inside : i < w) :
    (xs[pos+i]?).isSome = true := by
  have h := disjoint story xs unique
  have p := progress trace
  change count story k xs + widths story xs ks ≤ _ at h
  simp
  omega
#print axioms observed
end ThreadWindow

namespace ThreadWindow
theorem typed {C : Type} {comment : C → Prop} {story : C → Nat} {xs : List C}
    (trace : Cursor story xs ks pos) (unique : (k::ks).Nodup)
    (bound : w ≤ count story k xs) (inside : i < w)
    (elements : ∀ x ∈ xs, comment x) :
    ∃ x, xs[pos+i]? = some x ∧ comment x := by
  have h := observed trace unique bound inside
  cases eq : xs[pos+i]? with
  | none => simp [eq] at h
  | some v => exact ⟨v,rfl,elements v (List.mem_of_getElem? eq)⟩
#print axioms typed
end ThreadWindow

def main (args : List String) : IO Unit := do
  IO.FS.writeFile (args.head! ++ "/thread_window.rbs")
    "class ::Comment\nend\nclass ::CommentVoteHydrator\nend\nclass ::CommentVoteHydrator::StoryThreadWindow\n  def each: () { (::Comment) -> void } -> ::Integer\nend\n"
