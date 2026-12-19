import Poll

namespace Mutable.Interval.Poll

-- Least supported width in this graph, not necessarily in the source
-- program. An over-approximation can include spurious exits.
def need (q : Probe) (s : Node) : Option Nat :=
  let b := ref s q.readB
  let n := len s b
  if !exit q s then some 0
  else if cap q b ≤ n then none
  else if n ≤ initLen q b then some 0 else some n

def minimum (q : Probe) : List Node → Option Nat
  | [] => some 0
  | s::ss => do
      let x ← need q s
      let y ← minimum q ss
      return max x y

def supports (w : Nat) (x : Option Nat) : Bool := x.any (· ≤ w)

theorem localWidth (q : Probe) (s : Node) (w : Nat) :
    supports w (need q s) = (!exit q s || okEnd q (some w) s) := by
  simp only [need,okEnd]
  cases exit q s <;> simp [supports]
  split <;> simp_all <;> try omega
  split <;> simp_all <;> omega

theorem aggregate (q : Probe) (ss : List Node) (w : Nat) :
    supports w (minimum q ss) =
    ss.all (fun s => !exit q s || okEnd q (some w) s) := by
  induction ss with
  | nil => simp [minimum,supports]
  | cons s ss ih =>
    rw [List.all_cons, ← ih, ← localWidth, minimum]
    cases need q s <;> cases minimum q ss <;> simp [supports,Nat.max_le]

theorem characterize (q : Probe) (ss : List Node) (w : Nat) :
    passes q (some w) ss =
    (passes q none ss && supports w (minimum q ss)) := by
  rw [aggregate]
  simp only [passes,Bool.and_assoc]
  congr 1
  induction ss with
  | nil => rfl
  | cons s ss ih =>
    simp only [List.all_cons,ih]
    cases exit q s <;> simp [okEnd,Bool.and_assoc,Bool.and_left_comm,Bool.and_comm]

theorem least {q : Probe} {ss : List Node} {n : Nat}
    (complete : passes q none ss = true) (bound : minimum q ss = some n) (w : Nat) :
    passes q (some w) ss = true ↔ n ≤ w := by
  rw [characterize,complete,bound]
  simp [supports]

#print axioms least
end Mutable.Interval.Poll
