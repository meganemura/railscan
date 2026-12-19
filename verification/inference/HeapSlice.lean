namespace HeapSlice
variable {A B : Type}
abbrev Heap (A : Type) := A → Nat → Option A

def walk (h : Heap A) (root : A) : List Nat → Option A
  | [] => some root
  | k :: ks => (h root k).bind fun target => walk h target ks

-- Every outgoing slot from a retained cell has a matching fresh edge.
-- There need be no correspondence outside the slice.
structure Snapshot (s : A → Prop) (f : A → B) (h : Heap A) (g : Heap B) : Prop where
  distinct : ∀ x y, s x → s y → f x = f y → x = y
  closed : ∀ x k y, s x → h x k = some y → s y
  edge : ∀ x k, s x → g (f x) k = (h x k).map f

variable {s : A → Prop} {f : A → B} {h : Heap A} {g : Heap B}

theorem projection (snap : Snapshot s f h g) (x : A) (hx : s x) (ks : List Nat) :
    walk g (f x) ks = (walk h x ks).map f := by
  induction ks generalizing x with
  | nil => rfl
  | cons k ks ih =>
    rw [walk, walk, snap.edge x k hx]
    cases e : h x k with
    | none => rfl
    | some y => exact ih y (snap.closed x k y hx e)

def update [DecidableEq A] (h : Heap A) (x : A) (k : Nat) (y : A) : Heap A :=
  fun p i => if p = x ∧ i = k then some y else h p i

-- Strong writes commute with the copy only for retained destinations
-- and retained values. An arbitrary external write has no such premise.
theorem strong [DecidableEq A] [DecidableEq B]
    (snap : Snapshot s f h g) (x y : A) (k : Nat) (hx : s x) (hy : s y) :
    Snapshot s f (update h x k y) (update g (f x) k (f y)) := by
  refine ⟨snap.distinct, ?_, ?_⟩
  · intro p i q hp e
    unfold update at e
    split at e
    · cases e
      exact hy
    · exact snap.closed p i q hp e
  · intro p i hp
    have eq : f p = f x ↔ p = x := ⟨snap.distinct p x hp hx, congrArg f⟩
    simp only [update, eq, snap.edge p i hp]
    split <;> rfl

end HeapSlice
