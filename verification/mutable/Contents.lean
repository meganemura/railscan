import Pump

namespace Mutable.Interval.Poll
open Observer

-- Physical arrays indexed by allocation identity, independent of
-- rebinding. Every positive length delta is a foreign append.
abbrev Heap := Bool → List Tag

inductive Exec (q : Probe) (k : Nat) : Node → Heap → Prop where
  | initial : Exec q k (root q) (fun b => List.replicate (initLen q b) .token)
  | move : Exec q k s a → t ∈ next q k s →
      Exec q k t (fun b => a b ++ List.replicate (len t b - len s b) .external)

theorem lengthLower {q k s} (r : Actual q k s) (b : Bool) :
    initLen q b ≤ len s b := by
  induction r with
  | start => cases b <;> exact Nat.le_refl _
  | step _ e ih => exact Nat.le_trans ih (grows e b)

theorem realize {q k s} (r : Actual q k s) : ∃ a, Exec q k s a := by
  induction r with
  | start => exact ⟨_,.initial⟩
  | step _ e ih =>
    obtain ⟨a,ha⟩ := ih
    exact ⟨_,.move ha e⟩

theorem chunks (x : Tag) (m n : Nat) :
    List.replicate (m+n) x = List.replicate m x ++ List.replicate n x := by
  induction m with
  | zero => simp
  | succ m ih => rw [Nat.succ_add,List.replicate_succ,ih,List.replicate_succ,List.cons_append]

theorem contents {q k s a} (e : Exec q k s a) :
    Actual q k s ∧ ∀ b, a b = List.replicate (initLen q b) .token ++
      List.replicate (len s b - initLen q b) .external := by
  induction e with
  | initial =>
    refine ⟨.start,?_⟩
    intro b; cases b <;> simp [initLen,root,len]
  | @move s a t _ edge ih =>
    refine ⟨.step ih.1 edge,?_⟩
    intro b
    have low := lengthLower ih.1 b
    have hi := grows edge b
    dsimp only
    rw [ih.2,List.append_assoc,← chunks]
    rw [show len s b - initLen q b + (len t b - len s b) = len t b - initLen q b by omega]

theorem readBack {q k s a} (e : Exec q k s a) (w : Nat) :
    let b := ref s q.readB
    applyEdit (a b) (.splice 0 w [.fresh true]) =
      after (input (initLen q b) (len s b) w) := by
  simp only [after,input,before,pushes,(contents e).2]

theorem realDefeat {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (h : closed q k nodes = true) (order : ordered q k (seeded q) nodes = true)
    (pump : unboundedAt q k nodes = true) (w : Nat) :
    ∃ t a, Exec q k t a ∧ exit q t = true ∧
      Tag.external ∈ applyEdit (a (ref t q.readB)) (.splice 0 w [.fresh true]) := by
  obtain ⟨t,r,done,bad⟩ := defeat small size h order pump w
  obtain ⟨a,e⟩ := realize r
  exact ⟨t,a,e,done,by rw [readBack e w]; exact bad⟩

#print axioms realDefeat
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

def SafeAt (q : Probe) (k w : Nat) :=
  ∀ t a, Exec q k t a → exit q t = true →
    let xs := applyEdit (a (ref t q.readB)) (.splice 0 w [.fresh true])
    xs ≠ [] ∧ ∀ x ∈ xs, x = Tag.token

-- For a complete checked graph the gate is also necessary. If the graph
-- saturates, require a certified pump, rather than inferring danger
-- merely from information lost by the abstraction.
theorem exactGate {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (order : ordered q k (seeded q) nodes = true)
    (complete : classify q k nodes none = true)
    (evidence : minimum q nodes = none → unboundedAt q k nodes = true)
    (w : Nat) :
    classify q k nodes (some w) = true ↔ SafeAt q k w := by
  constructor
  · intro yes t a e done
    dsimp only
    rw [readBack e w]
    exact cleanExit small size yes (contents e).1 done
  · intro safe
    obtain ⟨valid,pass⟩ := Bool.and_eq_true_iff.mp complete
    cases eq : minimum q nodes with
    | none =>
      obtain ⟨t,a,e,done,bad⟩ := realDefeat small size (Bool.and_eq_true_iff.mp valid).1
        order (evidence eq) w
      have wrong := (safe t a e done).2 .external bad
      contradiction
    | some n =>
      refine Bool.and_eq_true_iff.mpr ⟨valid,(least pass eq w).mpr ?_⟩
      by_cases h : n ≤ w
      · exact h
      · obtain ⟨t,r,done,bad⟩ := smaller small size order eq (Nat.lt_of_not_ge h)
        obtain ⟨a,e⟩ := realize r
        rw [← readBack e w] at bad
        have wrong := (safe t a e done).2 .external bad
        contradiction

#print axioms exactGate
end Mutable.Interval.Poll
