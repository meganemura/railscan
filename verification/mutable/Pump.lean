import Lift
import Late

namespace Mutable.Interval.Poll

def fires (q : Probe) (s : Node) :=
  !(exit q s || limit s) && decide (s.pc ≠ (if q.early then 1 else 2) ∧
    s.pc ≠ (if q.early then 3 else 0))

def finishPath (q : Probe) (k : Nat) (s : Node) : Nat → Bool
  | 0 => exit q s
  | n+1 => match next q k s with
    | [] => exit q s
    | t::_ => finishPath q k (project q t) n

def repeatable (q : Probe) (k : Nat) (s : Node) :=
  let b := target k s
  fires q s && decide (project q (bump s b) = s) && finishPath q k s 81

theorem repeatFire {q k s u} (r : Actual q k u) (eq : project q u = s)
    (cycle : repeatable q k s = true) (n : Nat) :
    ∃ t, Actual q k t ∧ project q t = s ∧ n ≤ len t (target k s) := by
  induction n with
  | zero => exact ⟨u,r,eq,Nat.zero_le _⟩
  | succ n ih =>
    obtain ⟨t,run,pr,lower⟩ := ih
    obtain ⟨⟨enabled,loop⟩,_⟩ := show (fires q s = true ∧ project q (bump s (target k s)) = s) ∧
        finishPath q k s 81 = true from by
      simpa only [repeatable,Bool.and_eq_true_iff,decide_eq_true_eq] using cycle
    have e : fires q t = true := by
      rw [← pr] at enabled
      simpa only [fires,sameStop,show (project q t).pc = t.pc from rfl] using enabled
    simp only [fires,Bool.and_eq_true_iff,Bool.not_eq_true',decide_eq_true_eq] at e
    have targetEq : target k s = target k t := by rw [← pr]; rfl
    refine ⟨bump t (target k s),.step run ?_,?_,?_⟩
    · rw [next,ite_eq_right (by simp [e.1]),ite_eq_right e.2.1,ite_eq_right e.2.2,targetEq]
      exact List.mem_cons_of_mem _ (List.mem_singleton.mpr rfl)
    · rw [← bumpProj q t,pr,loop]
    · cases h : target k s <;> rw [h] at lower <;> exact Nat.succ_le_succ lower

theorem grows {q k s t} (h : t ∈ next q k s) (b : Bool) : len s b ≤ len t b := by
  have adv : len (advance s) b = len s b := rfl
  have plus : ∀ v d, len v b ≤ len (bump v d) b := by
    intro v d; cases b <;> cases d <;> simp [bump,len]
  unfold next at h
  generalize (if q.early then 1 else 2 : Nat) = j at h
  generalize (if q.early then 3 else 0 : Nat) = l at h
  split at h
  · contradiction
  split at h
  · simp only [List.mem_singleton] at h
    subst t; exact Nat.le_refl _
  split at h
  · simp only [List.mem_singleton] at h
    subst t; split
    · exact Nat.le_trans (Nat.le_of_eq adv.symm) (plus _ _)
    · exact Nat.le_refl _
  · simp only [List.mem_cons,List.not_mem_nil,or_false] at h
    rcases h with rfl | rfl
    · exact Nat.le_refl _
    · exact plus _ _

end Mutable.Interval.Poll

namespace Mutable.Interval.Poll

theorem resume {q k u n} (small : q.threshold < 21) (run : Actual q k u)
    (path : finishPath q k (project q u) n = true) (b : Bool) :
    ∃ t, Actual q k t ∧ exit q t = true ∧ len u b ≤ len t b := by
  induction n generalizing u with
  | zero =>
    have e : exit q (project q u) = true := path
    have bound := steps run
    simp only [exit,decide_eq_true_eq,sizeProj] at e
    rw [show cap q q.source = 21 by simp [cap]] at e
    change u.pc = 0 ∧ u.i = min (len u q.source) 21 at e
    exact ⟨u,run,decide_eq_true ⟨e.1,by omega⟩,Nat.le_refl _⟩
  | succ n ih =>
    rw [finishPath] at path
    cases eq : next q k (project q u) with
    | nil =>
      have e : exit q (project q u) = true := by simpa [eq] using path
      have bound := steps run
      simp only [exit,decide_eq_true_eq,sizeProj] at e
      rw [show cap q q.source = 21 by simp [cap]] at e
      change u.pc = 0 ∧ u.i = min (len u q.source) 21 at e
      exact ⟨u,run,decide_eq_true ⟨e.1,by omega⟩,Nat.le_refl _⟩
    | cons s ss =>
      have mem : project q s ∈ (next q k u).map (project q) := by
        rw [← simulation small,eq]; simp
      obtain ⟨v,h,matchEq⟩ := List.mem_map.mp mem
      -- The projected successor of a saturated node must be capped
      -- again, even when the resume path performs a guarded push.
      have nextPath : finishPath q k (project q v) n = true := by
        rw [matchEq]
        simpa [eq] using path
      obtain ⟨t,r,e,bound⟩ := ih (.step run h) nextPath
      exact ⟨t,r,e,Nat.le_trans (grows h b) bound⟩

end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

def unboundedAt (q : Probe) (k : Nat) (nodes : List Node) :=
  nodes.any fun s => repeatable q k s &&
    nodes.all fun t => !exit q t || decide (ref t q.readB = target k s)

theorem defeat {q k nodes} (small : q.threshold < 21) (size : q.size < 21)
    (h : closed q k nodes = true) (order : ordered q k (seeded q) nodes = true)
    (pump : unboundedAt q k nodes = true) (width : Nat) :
    ∃ t, Actual q k t ∧ exit q t = true ∧
      Tag.external ∈ after (input (initLen q (ref t q.readB)) (len t (ref t q.readB)) width) := by
  obtain ⟨s,member,pair⟩ := List.any_eq_true.mp pump
  obtain ⟨cycle,reads⟩ := Bool.and_eq_true_iff.mp pair
  obtain ⟨u,run,pr⟩ := onto small size order s member
  let b := target k s
  obtain ⟨v,r,e,large⟩ := repeatFire run pr cycle (width + initLen q b + 1)
  have path : finishPath q k (project q v) 81 = true := by
    rw [e]; exact (Bool.and_eq_true_iff.mp cycle).2
  obtain ⟨t,rt,done,grow⟩ := resume small r path b
  have terminal : exit q (project q t) = true := by
    have bound := steps rt
    simp only [exit,decide_eq_true_eq] at done ⊢
    rw [sizeProj,show cap q q.source = 21 by simp [cap]]
    exact ⟨done.1,by rw [← done.2]; change t.i = min t.i 21; omega⟩
  have same : ref t q.readB = b := by
    have all := List.all_eq_true.mp reads _ (inside h (refine small size rt))
    simp only [terminal,Bool.not_true,Bool.false_or,decide_eq_true_eq] at all
    exact all
  refine ⟨t,rt,done,?_⟩
  rw [same]
  have big : width + initLen q b + 1 ≤ len t b := Nat.le_trans large grow
  simp [after,input,before,pushes,applyEdit,span,Sigfactory.ArrayGap.splice,tag,
    List.drop_append,List.drop_replicate]
  omega

#print axioms defeat
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

theorem smaller {q k nodes n} (small : q.threshold < 21) (size : q.size < 21)
    (order : ordered q k (seeded q) nodes = true)
    (bound : minimum q nodes = some n)
    {width : Nat} (lt : width < n) :
    ∃ t, Actual q k t ∧ exit q t = true ∧
      Tag.external ∈ after (input (initLen q (ref t q.readB)) (len t (ref t q.readB)) width) := by
  have miss : nodes.all (fun s => !exit q s || okEnd q (some width) s) = false := by
    rw [← aggregate,bound]
    simp [supports,lt]
  obtain ⟨s,mem,bad⟩ := List.all_eq_false.mp miss
  have satisfied := List.all_eq_true.mp (show nodes.all
      (fun t => !exit q t || okEnd q (some n) t) = true by
        rw [← aggregate,bound]; simp [supports]) s mem
  simp at bad
  simp only [bad.1,Bool.not_true,Bool.false_or,okEnd,decide_eq_true_eq] at satisfied
  have dirty : initLen q (ref s q.readB) < len s (ref s q.readB) ∧
      width < len s (ref s q.readB) := by
    simpa [okEnd,satisfied.1] using bad.2
  obtain ⟨t,run,rfl⟩ := onto small size order s mem
  have e := bad.1
  have steps' := steps run
  simp only [exit,decide_eq_true_eq,sizeProj] at e
  rw [show cap q q.source = 21 by simp [cap]] at e
  change t.pc = 0 ∧ t.i = min (len t q.source) 21 at e
  refine ⟨t,run,decide_eq_true ⟨e.1,by omega⟩,?_⟩
  simp only [sizeProj] at dirty
  change initLen q (ref t q.readB) < min (len t (ref t q.readB)) (cap q (ref t q.readB)) ∧
    width < min (len t (ref t q.readB)) (cap q (ref t q.readB)) at dirty
  simp [after,input,before,pushes,applyEdit,span,Sigfactory.ArrayGap.splice,tag,
    List.drop_append,List.drop_replicate]
  omega

#print axioms smaller
end Mutable.Interval.Poll
