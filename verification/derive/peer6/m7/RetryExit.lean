namespace RetryExit

-- An attempt may mutate any state. A falsey lookup executes bare return.
variable {S V : Type}
inductive Exit (S : Type)
  | completed (state : S)
  | returned (state : S)
  | raised

inductive Times (attempt : S → Option (Bool × S) → Prop) : Nat → S → Exit S → Prop
  | done : Times attempt 0 s (.completed s)
  | failure : attempt s none → Times attempt (n+1) s .raised
  | fresh : attempt s (some (false,t)) → Times attempt (n+1) s (.returned t)
  | collision : attempt s (some (true,u)) → Times attempt n u e → Times attempt (n+1) s e

inductive Method (attempt : S → Option (Bool × S) → Prop)
    (nilValue : V) (tail : S → V → S → Prop) (n : Nat) (s : S) : V → S → Prop
  | escaped : Times attempt n s (.returned t) → Method attempt nilValue tail n s nilValue t
  | resumed : Times attempt n s (.completed u) → tail u v t → Method attempt nilValue tail n s v t

theorem exact (attempt : S → Option (Bool × S) → Prop)
    (nilValue : V) (tail : S → V → S → Prop) (n : Nat) (s : S) :
    (∀ v t, Method attempt nilValue tail n s v t → v = nilValue) ↔
    (∀ u, Times attempt n s (.completed u) → ∀ v t, tail u v t → v = nilValue) := by
  constructor
  · exact fun h _ path _ _ last => h _ _ (.resumed path last)
  · intro h v t run
    cases run with
    | escaped => rfl
    | resumed path last => exact h _ path _ _ last

theorem createCode {a : S → Option (Bool × S) → Prop} {nilValue : V}
    (run : Method a nilValue (fun _ _ _ => False) n s v t) :
    v = nilValue :=
  (exact a nilValue _ n s).mpr (fun _ _ _ _ h => False.elim h) _ _ run

-- If the trailing raise becomes a normal return, collision can expose it.
example : Method (fun (_ : Unit) x => x = some (true,())) false
    (fun _ v _ => v = true) 1 () true () :=
  .resumed (.collision rfl .done) rfl

#print axioms exact
#print axioms createCode
end RetryExit
