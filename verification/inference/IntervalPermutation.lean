import Std.Tactic

namespace IntervalPermutation

-- k is the normalized left rotation. A query at j reads the original
-- offset below. The two pieces are the same as YieldBuffer.permute.
def source (n k j : Nat) := if j < n-k then j+k else j-(n-k)
def destination (n k i : Nat) := if k ≤ i then i-k else n-k+i

def split (n k lo hi j : Nat) : Prop :=
  (k < hi ∧ max lo k - k ≤ j ∧ j < hi - k) ∨
  (lo < k ∧ n-k+lo ≤ j ∧ j < n-k+min hi k)

variable {n k lo hi i j : Nat}

theorem left_inverse (hk : k ≤ n) (h : i < n) :
    source n k (destination n k i) = i := by
  unfold source destination
  repeat' first | split | omega

theorem right_inverse (hk : k ≤ n) (h : j < n) :
    destination n k (source n k j) = j := by
  unfold destination source
  repeat' first | split | omega

theorem rotated (hk : k ≤ n) (hh : hi ≤ n) (h : j < n) :
    split n k lo hi j ↔ lo ≤ source n k j ∧ source n k j < hi := by
  unfold split source
  repeat' first | split | omega

theorem reversed (hh : hi ≤ n) (h : j < n) :
    (n-hi ≤ j ∧ j < n-lo) ↔ lo ≤ n-1-j ∧ n-1-j < hi := by omega

theorem all_intervals (hk : k ≤ n) (h : j < n)
    (ranges : List (Nat × Nat)) (valid : ∀ r ∈ ranges, r.2 ≤ n) :
    (∃ r ∈ ranges, split n k r.1 r.2 j) ↔
    (∃ r ∈ ranges, r.1 ≤ source n k j ∧ source n k j < r.2) := by
  constructor
  · rintro ⟨r, mem, ev⟩
    exact ⟨r, mem, (rotated hk (valid r mem) h).mp ev⟩
  · rintro ⟨r, mem, ev⟩
    exact ⟨r, mem, (rotated hk (valid r mem) h).mpr ev⟩

end IntervalPermutation
