namespace Recovery
abbrev Name := List Nat

-- Bytes of fixed literal segments, after encoding. Unknown interpolations
-- can contain arbitrary bytes including the empty string.
def possible (left right target : Name) :=
  left.length + right.length ≤ target.length ∧
  target.take left.length = left ∧ target.drop (target.length - right.length) = right

theorem covers (left middle right : Name) : possible left right (left ++ middle ++ right) := by
  unfold possible
  simp only [List.length_append]
  refine ⟨by omega, ?_, ?_⟩
  · rw [List.append_assoc]; simp
  · rw [Nat.add_sub_cancel]; simp

variable {V : Type}
def install (prev : Name → V) (name : Name) (v : V) (target : Name) :=
  if target = name then v else prev target

theorem unreachable {left right target : Name} (miss : ¬ possible left right target)
    (prev : Name → V) (middle : Name) (v : V) :
    install prev (left ++ middle ++ right) v target = prev target := by
  have ne : target ≠ left ++ middle ++ right := fun h => miss (h.symm ▸ covers left middle right)
  unfold install; split <;> first | contradiction | rfl

-- H12: each arm bounds values in the state at the final read.
variable {S K : Type}
def unionBound (admits : S → K → V → Prop) (ks : List K) (s : S) (v : V) :=
  ∃ k ∈ ks, admits s k v

theorem join {admits : S → K → V → Prop} {a b : S → V → Prop}
    {left right : List K}
    (lhs : ∀ s v, a s v → unionBound admits left s v)
    (rhs : ∀ s v, b s v → unionBound admits right s v)
    (covered : a s v ∨ b s v) :
    unionBound admits (left ++ right) s v := by
  rcases covered with h | h
  · obtain ⟨k,m,t⟩ := lhs _ _ h
    exact ⟨k,List.mem_append_left _ m,t⟩
  · obtain ⟨k,m,t⟩ := rhs _ _ h
    exact ⟨k,List.mem_append_right _ m,t⟩

#print axioms unreachable
#print axioms join
end Recovery

namespace Recovery
variable {S V K : Type}

-- A hit returns the captured value. A miss returns the RHS even if the
-- store invokes a setter returning something else.
inductive Memo (read : S → V → S → Prop) (truthy : V → Prop)
    (rhs store : S → V → S → Prop) : S → V → S → Prop
  | hit : read s v t → truthy v → Memo read truthy rhs store s v t
  | miss : read s old u → ¬ truthy old → rhs u v z → store z v t →
      Memo read truthy rhs store s v t

theorem memoUnion {read rhs store : S → V → S → Prop} {truthy : V → Prop}
    {admits : S → K → V → Prop} {cached fresh : List K}
    (hits : ∀ s v t, read s v t → truthy v → unionBound admits cached t v)
    (misses : ∀ u v z, rhs u v z → unionBound admits fresh z v)
    (frame : ∀ z v t, store z v t → unionBound admits fresh z v → unionBound admits fresh t v)
    (run : Memo read truthy rhs store s v t) :
    unionBound admits (cached ++ fresh) t v := by
  cases run with
  | hit r q =>
    obtain ⟨k,m,h⟩ := hits _ _ _ r q
    exact ⟨k,List.mem_append_left _ m,h⟩
  | miss _ _ eval write =>
    obtain ⟨k,m,h⟩ := frame _ _ _ write (misses _ _ _ eval)
    exact ⟨k,List.mem_append_right _ m,h⟩

-- Fixed name boundaries do not constrain hook effects during interpolation.
example : ¬ possible [97] [] [98] := by simp [possible]
example : install (fun _ => 1) [98] 2 [98] ≠ 1 := by decide

#print axioms memoUnion
end Recovery

namespace Recovery
theorem exactName {left right target : Name} :
    possible left right target ↔ ∃ middle : Name, target = left ++ middle ++ right := by
  constructor
  · rintro ⟨len,first,last⟩
    let n := target.length - right.length
    refine ⟨(target.take n).drop left.length, ?_⟩
    have pre : (target.take n).take left.length = left := by
      rw [List.take_take, Nat.min_eq_left (show left.length ≤ n by unfold n; omega)]
      exact first
    have prefixEq := List.take_append_drop left.length (target.take n)
    rw [pre] at prefixEq
    rw [prefixEq]
    have both := List.take_append_drop n target
    unfold n at *
    rw [last] at both
    exact both.symm
  · rintro ⟨m,rfl⟩
    exact covers _ _ _

structure Write (V : Type) where
  left : Name
  middle : Name
  right : Name
  value : V

variable {V : Type}
def execute (prev : Name → V) (w : Write V) :=
  install prev (w.left ++ w.middle ++ w.right) w.value

def safe (target : Name) (ok : V → Prop) (w : Write V) :=
  possible w.left w.right target → ok w.value

theorem maintain (prev : Name → V) (ops : List (Write V))
    (base : ok (prev target)) (covered : ∀ w ∈ ops, safe target ok w) :
    ok ((ops.foldl execute prev) target) := by
  induction ops generalizing prev with
  | nil => exact base
  | cons w ws ih =>
    apply ih
    · unfold execute install
      split
      · rename_i h
        exact covered w (by simp) (exactName.mpr ⟨_,h⟩)
      · exact base
    · exact fun x m => covered x (by simp [m])

#print axioms exactName
#print axioms maintain
end Recovery

namespace Recovery
variable {V : Type}
def bounded (left right : Name) (choices : List Name) :=
  choices.map (fun m => left ++ m ++ right)

theorem freshTable {choices : List Name} {left right target m : Name}
    (bound : m ∈ choices) (outside : target ∉ bounded left right choices)
    (prev : Name → V) (v : V) :
    install prev (left ++ m ++ right) v target = prev target := by
  unfold install
  split
  · rename_i h
    exact False.elim (outside (List.mem_map.mpr ⟨m,bound,h.symm⟩))
  · rfl

-- Freshness at allocation does not entail membership after an element write.
example : install (fun _ => 0) ([] ++ [97] ++ [33]) 1 [97,33] ≠ 0 ∧
    [97,33] ∉ bounded [] [33] [[98]] := by decide

#print axioms freshTable
end Recovery
