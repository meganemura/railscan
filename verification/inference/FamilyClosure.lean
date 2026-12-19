namespace FamilyClosure

-- A slot has either no evidence or one provisional value. Edges include
-- both dynamically discovered targets and family peers. Validity at the
-- source of each edge is checked independently of graph reachability.
abbrev Node := Nat
abbrev Edge := Node → Node → Prop
abbrev Mark := Node → Prop

inductive Invalid (uses : Edge) (bad : Mark) : Node → Prop where
  | initial {n} : bad n → Invalid uses bad n
  | depends {n m} : uses n m → Invalid uses bad m → Invalid uses bad n

def Closed (uses : Edge) (bad keep : Mark) : Prop :=
  (∀ i, keep i → ¬ bad i) ∧ (∀ i j, keep i → uses i j → keep j)

-- No grounded consumer of a rejected premise can remain.
theorem retract {uses bad keep} (ok : Closed uses bad keep) {n}
    (h : Invalid uses bad n) : ¬keep n := by
  induction h with
  | initial conflict => exact fun k => ok.1 _ k conflict
  | depends edge _ ih => exact fun k => ih (ok.2 _ _ k edge)

-- Retraction cannot erase an independent solution. The complement of
-- the least invalidation set is the largest dependency-closed subset.
theorem maximal (uses bad) :
    Closed uses bad (fun i => ¬ Invalid uses bad i) ∧
    ∀ keep, Closed uses bad keep → ∀ i, keep i → ¬ Invalid uses bad i := by
  constructor
  · constructor
    · exact fun _ k conflict => k (.initial conflict)
    · exact fun _ _ k edge revoked => k (.depends edge revoked)
  · exact fun _ ok _ k revoked => retract ok revoked k

-- Semantic premise for a direct result or a generated method:
-- assuming only the evidence it actually reads, its proposition holds.
-- Constructor ranks strictly order data edges; family equality does not
-- supply a data seed and is used only as an extra veto.
theorem grounded {uses data : Edge} {bad keep fact : Mark} (ok : Closed uses bad keep)
    (rank : Node → Nat) (subset : ∀ i j, data i j → uses i j)
    (lower : ∀ i j, keep i → data i j → rank j < rank i)
    (localRule : ∀ i, ¬bad i → (∀ j, data i j → fact j) → fact i) :
    ∀ i, keep i → fact i := by
  have step : ∀ n i, rank i < n → keep i → fact i := by
    intro n
    induction n with
    | zero => intro i h; exact False.elim (Nat.not_lt_zero _ h)
    | succ n ih =>
      intro i h active
      apply localRule i (ok.1 i active)
      intro j edge
      exact ih j (Nat.lt_of_lt_of_le (lower i j active edge) (Nat.le_of_lt_succ h))
        (ok.2 i j active (subset i j edge))
  exact fun i => step (rank i + 1) i (Nat.lt_succ_self _)

end FamilyClosure
