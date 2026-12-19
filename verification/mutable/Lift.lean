import Width

namespace Mutable.Interval.Poll

theorem liftRun {q : Probe} {s k} (small : q.threshold < 21) (size : q.size < 21)
    (r : Reached q k s) : ∃ u, Actual q k u ∧ project q u = s := by
  induction r with
  | start =>
    refine ⟨root q,.start,?_⟩
    simp [project,root,cap,initLen]
    split <;> split <;> omega
  | @step s t _ edge ih =>
    obtain ⟨u,run,rfl⟩ := ih
    have mem := List.mem_map_of_mem (f := project q) edge
    rw [simulation small] at mem
    obtain ⟨v,link,e⟩ := List.mem_map.mp mem
    exact ⟨v,.step run link,e⟩

abbrev Bank := Std.HashSet Node

def extend (q : Probe) (bank : Bank) : List Node → Bank
  | [] => bank
  | n::ns => extend q (bank.insert (project q n)) ns

def ordered (q : Probe) (k : Nat) (bank : Bank) : List Node → Bool
  | [] => true
  | n::ns => bank.contains n && ordered q k (extend q bank (next q k n)) ns

def real (q : Probe) (k : Nat) (bank : Bank) := ∀ n ∈ bank, Reached q k n

theorem extendReal {q k bank ns} (h : real q k bank)
    (edges : ∀ t ∈ ns, Reached q k (project q t)) :
    real q k (extend q bank ns) := by
  induction ns generalizing bank with
  | nil => exact h
  | cons n ns ih =>
    apply ih
    · intro v hv
      simp only [Std.HashSet.mem_insert] at hv
      rcases hv with same | prior
      · simp at same
        subst v
        exact edges n (by simp)
      · exact h v prior
    · exact fun t ht => edges t (by simp [ht])

theorem reachAll {q k bank nodes} (h : real q k bank) (ok : ordered q k bank nodes = true) :
    ∀ v ∈ nodes, Reached q k v := by
  induction nodes generalizing bank with
  | nil => simp
  | cons s ss ih =>
    obtain ⟨member,rest⟩ := Bool.and_eq_true_iff.mp ok
    have r := h s (Std.HashSet.contains_iff_mem.mp member)
    intro v hv
    rcases List.mem_cons.mp hv with rfl | later
    · exact r
    · exact ih (extendReal h (fun _ e => .step r e)) rest v later

def seeded (q : Probe) : Bank := (∅ : Bank).insert (root q)

theorem onto {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (proof : ordered q k (seeded q) nodes = true) :
    ∀ s ∈ nodes, ∃ u, Actual q k u ∧ project q u = s := by
  have seed : real q k (seeded q) := by
    intro v hv
    simp [seeded] at hv
    subst v
    exact .start
  exact fun s hs => liftRun small size (reachAll seed proof s hs)

#print axioms onto
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll

def cutWitness (q : Probe) (nodes : List Node) :=
  nodes.any fun s => limit s && !exit q s

theorem realCut {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (proof : ordered q k (seeded q) nodes = true) (cut : cutWitness q nodes = true) :
    ∃ t, Actual q k t ∧ t.i = 20 ∧ t.pc = 0 ∧ len t q.source ≠ t.i := by
  obtain ⟨s,mem,bad⟩ := List.any_eq_true.mp cut
  obtain ⟨u,r,rfl⟩ := onto small size proof s mem
  have bound := steps r
  simp only [limit,exit,Bool.and_eq_true_iff,Bool.not_eq_true',decide_eq_true_eq,
    decide_eq_false_iff_not,sizeProj] at bad
  rw [show cap q q.source = 21 by simp [cap]] at bad
  change (u.pc = 0 ∧ 20 ≤ u.i) ∧ ¬(u.pc = 0 ∧ u.i = min (len u q.source) 21) at bad
  exact ⟨u,r,by omega,bad.1.1,by omega⟩

#print axioms realCut
end Mutable.Interval.Poll
