namespace LoopExit
variable {S V : Type}
inductive Step (S V : Type) where
  | again (s : S)
  | stop (s : S) (result : V)
  | escape (s : S) (value : V)
  | other

-- Only ordinary returns from the method itself. A break exits the send.
inductive Normal (body : S → Step S V → Prop) : S → V → S → Prop
  | caught : body s (.stop t v) → Normal body s v t
  | next : body s (.again u) → Normal body u v t → Normal body s v t

inductive Reach (body : S → Step S V → Prop) (start : S) : S → Prop
  | here : Reach body start start
  | more : Reach body start s → body s (.again u) → Reach body start u

theorem exactBound {body : S → Step S V → Prop} {start : S} {ok : S → V → Prop} :
    (∀ v t, Normal body start v t → ok t v) ↔
    (∀ s, Reach body start s → ∀ t v, body s (.stop t v) → ok t v) := by
  constructor
  · intro h s reached
    have lift : ∀ v t, Normal body s v t → Normal body start v t := by
      induction reached with
      | here => exact fun _ _ n => n
      | more _ again ih => exact fun _ _ n => ih _ _ (.next again n)
    exact fun t v stop => h v t (lift v t (.caught stop))
  · intro h v t n
    have r : Reach body start start := .here
    suffices ∀ u, Normal body u v t → Reach body start u → ok t v from this start n r
    clear n
    intro u run
    induction run with
    | caught stop => exact fun path => h _ path _ _ stop
    | next again _ ih => exact fun path => ih (.more path again)

#print axioms exactBound
end LoopExit

namespace LoopExit
variable {S V : Type}
theorem bottom {body : S → Step S V → Prop} {start : S} :
    (∀ v t, Normal body start v t → False) ↔
    (∀ s, Reach body start s → ∀ t v, ¬ body s (.stop t v)) :=
  exactBound (ok := fun _ _ => False)

-- A loop with arbitrary earlier iterations and a reachable exhaustion
-- cannot use bottom, even if no explicit break occurs.
example : Normal (fun (s : Nat) e => e = .again (s+1) ∨ e = .stop s [1]) 0 [1] 1 :=
  .next (.inl rfl) (.caught (.inr rfl))
#print axioms bottom
end LoopExit

namespace LoopExit
variable {E V : Type}

-- Each next consumes one item. Empty state raises StopIteration with
-- the enumerator's final result. No other block effects or exits here.
def drain (result : V) : List E → Step (List E) V → Prop
  | [], e => e = .stop [] result
  | _ :: xs, e => e = .again xs

theorem exhaust (xs : List E) (result : V) :
    Normal (drain result) xs result [] := by
  induction xs with
  | nil => exact .caught rfl
  | cons x xs ih => exact .next rfl ih

theorem onlyResult {xs ys : List E} {result v : V}
    (h : Normal (drain result) xs v ys) : v = result ∧ ys = [] := by
  induction h with
  | @caught s t w stop =>
    cases s <;> simp [drain] at stop
    exact ⟨stop.2,stop.1⟩
  | next _ _ ih => exact ih

theorem resultBound (xs : List E) (result : V) (ok : V → Prop) :
    (∀ v ys, Normal (drain result) xs v ys → ok v) ↔ ok result := by
  constructor
  · exact fun h => h _ _ (exhaust xs result)
  · intro h v ys run
    rw [(onlyResult run).1]
    exact h

#print axioms resultBound
end LoopExit
