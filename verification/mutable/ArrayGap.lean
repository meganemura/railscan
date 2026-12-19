namespace Sigfactory.ArrayGap

variable {V : Type}

-- Nonnegative normalized start on a normal path. An empty insert
-- is a separate identity case. Fill with a count replaces that many
-- entries, and a slice assignment may replace a different count.
def splice (missing : V) (a : List V) (start removed : Nat) (added : List V) :=
  a.take start ++ List.replicate (start - a.length) missing ++
    added ++ a.drop (start + removed)

theorem member {P : V → Prop} {a added : List V} {missing : V}
    {start removed : Nat} (prior : ∀ x ∈ a, P x) (values : ∀ x ∈ added, P x) :
    ∀ x ∈ splice missing a start removed added, P x ∨ (x = missing ∧ a.length < start) := by
  intro x h
  simp only [splice, List.mem_append] at h
  rcases h with ((old | pad) | new) | tail
  · exact .inl (prior _ (List.mem_of_mem_take old))
  · simp [List.mem_replicate] at pad
    right
    exact ⟨by grind, by omega⟩
  · exact .inl (values _ new)
  · exact .inl (prior _ (List.mem_of_mem_drop tail))

theorem adequate {P : V → Prop} {a added : List V} {missing : V}
    {start removed floor : Nat} (prior : ∀ x ∈ a, P x) (values : ∀ x ∈ added, P x)
    (lower : floor ≤ a.length) (ok : start ≤ floor) :
    ∀ x ∈ splice missing a start removed added, P x := by
  intro x h
  rcases member prior values x h with good | gap
  · exact good
  · omega

theorem necessary {P : V → Prop} {a added : List V} {missing : V}
    {start removed : Nat} (bad : ¬ P missing) (gap : a.length < start) :
    ¬ ∀ x ∈ splice missing a start removed added, P x := by
  intro h
  apply bad
  apply h
  simp [splice, List.mem_replicate]
  omega

theorem size (a added : List V) (missing : V) (start removed : Nat) :
    (splice missing a start removed added).length =
    max a.length start - min (a.length - start) removed + added.length := by
  simp [splice]
  omega

-- Negative insert starts one position later than negative assignment.
-- Out-of-range negative starts either raise or clamp to zero for fill.
def offset (len : Nat) (i : Int) (insert : Bool) :=
  if i < 0 then (Int.ofNat len + i + (if insert then 1 else 0)).toNat else i.toNat

theorem negative (len : Nat) (i : Int) (ins : Bool) (h : i < 0) :
    offset len i ins ≤ len := by
  cases ins <;> simp [offset, h] <;> omega

theorem floorSound (floor len : Nat) (i : Int) (ins : Bool)
    (h : floor ≤ len) (ok : offset floor i ins ≤ floor) :
    offset len i ins ≤ len := by
  by_cases hi : i < 0
  · exact negative len i ins hi
  · simpa [offset, hi] using Nat.le_trans (by simpa [offset, hi] using ok : i.toNat ≤ floor) h

end Sigfactory.ArrayGap
