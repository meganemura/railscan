namespace JointAlias
abbrev Env := Nat → Bool
abbrev Tuple := Nat → Nat
abbrev Region := Env → Prop

-- One lookup world per tree. Each leaf must cover all normal results
-- of every pure selector on that region, including recursive calls.
inductive Tree where
  | gap
  | leaf (out : Tuple)
  | fork (gate : Nat) (lo hi : Tree)

def Certified (run : Env → Nat → Nat → Prop) : Tree → Region → Prop
  | .gap, _ => False
  | .leaf out, r => ∀ e, r e → ∀ i x, run e i x → out i = x
  | .fork k l h, r =>
      Certified run l (fun e => r e ∧ e k = false) ∧
      Certified run h (fun e => r e ∧ e k = true)

def collect : Tree → List Tuple
  | .gap => []
  | .leaf out => [out]
  | .fork _ l h => collect l ++ collect h

theorem coverage {run : Env → Nat → Nat → Prop} {t : Tree} {r : Region}
    (ok : Certified run t r) {e : Env} (active : r e)
    {values : Tuple} (actual : ∀ i, run e i (values i)) :
    values ∈ collect t := by
  induction t generalizing r with
  | gap => exact False.elim ok
  | leaf out =>
    have eq : out = values := funext fun i => ok e active i _ (actual i)
    simp [collect, eq]
  | fork k l h il ih =>
    rw [Certified] at ok
    rw [collect, List.mem_append]
    cases b : e k with
    | false => exact Or.inl (il ok.1 ⟨active, b⟩)
    | true => exact Or.inr (ih ok.2 ⟨active, b⟩)

-- Array contents in reverse order, with standard push and pop.
abbrev Heap := Nat → List Nat
def repair (s : Heap) (a b v : Nat) : Heap :=
  let pushed := fun i => if i = a then v :: s i else s i
  fun i => if i = b then (pushed i).tail else pushed i

theorem preserves {run : Env → Nat → Nat → Prop} {t : Tree} {r : Region}
    (ok : Certified run t r) {e : Env} (active : r e)
    {values : Tuple} (actual : ∀ i, run e i (values i))
    (same : ∀ out ∈ collect t, out 0 = out 1) (s : Heap) (v : Nat) :
    repair s (values 0) (values 1) v = s := by
  rw [same values (coverage ok active actual)]
  funext i
  by_cases h : i = values 1 <;> simp [repair, h]

end JointAlias
