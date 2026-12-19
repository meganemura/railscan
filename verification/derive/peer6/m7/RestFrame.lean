namespace RestFrame
-- Shared state includes self, global heap, control point and effects.
-- Frame is the private argument vector. Erasure requires step simulation,
-- including any effects from callbacks, exceptions and external calls.
variable {V S : Type}
inductive Run (step : List V → S → S → Prop)
    (done : List V → S → V → Prop) (args : List V) : S → V → Prop where
  | finish : done args s v → Run step done args s v
  | more : step args s t → Run step done args t v → Run step done args s v

structure Hidden (step : List V → S → S → Prop)
    (done : List V → S → V → Prop) : Prop where
  move : ∀ a s t, step a s t → step [] s t
  exit : ∀ a s v, done a s v → done [] s v

theorem erase {step done a s v} (h : Hidden (V:=V) (S:=S) step done)
    (r : Run step done a s v) : Run step done [] s v := by
  induction r with
  | finish e => exact .finish (h.exit _ _ _ e)
  | more e _ ih => exact .more (h.move _ _ _ e) ih

theorem polymorphic {step done s} {R : V → Prop}
    (h : Hidden (V:=V) (S:=S) step done)
    (base : ∀ v, Run step done [] s v → R v) :
    ∀ (A : V → Prop) a, (∀ x ∈ a, A x) → ∀ v, Run step done a s v → R v :=
  fun _ _ _ v r => base v (erase h r)

-- Forwarding the frame length violates the exit simulation.
example : ¬ Hidden (fun (_ : List Nat) (_ _ : Unit) => False)
    (fun a _ v => v = a.length) := by
  intro h
  have bad := h.exit [1] () 1 rfl
  contradiction
#print axioms polymorphic
end RestFrame
