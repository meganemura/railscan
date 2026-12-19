import Poll

namespace Mutable.Interval.Poll
open Observer

def target (k : Nat) (s : Node) := if k = 0 then false else if k = 1 then true else s.b

def resetOK (q : Probe) (k : Nat) (dst late : Bool) (s : Node) :=
  let r := ref s q.readB
  decide ((ref s dst = r ∨ len s r ≤ initLen q r) ∧ (late = false ∨ target k s ≠ r))

def resetPass (q : Probe) (k : Nat) (dst late : Bool) (nodes : List Node) :=
  nodes.all fun s => !exit q s || resetOK q k dst late s

def resetGate (q : Probe) (k : Nat) (dst late : Bool) (nodes : List Node) :=
  classify q k nodes none && resetPass q k dst late nodes

-- Late writes occur only when the last poll targets the read receiver.
def result (q : Probe) (k : Nat) (dst late : Bool) (s : Node) (calls : Nat) :=
  let r := ref s q.readB
  let a := before (observed q s)
  let b := if ref s dst = r then applyEdit a (.replace [.fresh true]) else a
  if late && target k s == r then batch (List.replicate calls (.push .outside)) b else b

theorem unsaturate {q : Probe} (size : q.size < 21) (b : Bool) :
    initLen q b < cap q b := by
  have : initLen q b < 21 := by unfold initLen; split <;> omega
  unfold cap
  split <;> omega

theorem resetSound {q k s nodes dst late} (small : q.threshold < 21) (size : q.size < 21)
    (yes : resetGate q k dst late nodes = true)
    (run : Actual q k s) (done : exit q s = true) :
    resetOK q k dst late s = true := by
  obtain ⟨accepted,all⟩ := Bool.and_eq_true_iff.mp yes
  have h := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp accepted).1).1
  have mem := inside h (refine small size run)
  have ok := List.all_eq_true.mp all _ mem
  have finish : exit q (project q s) = true := by
    have bound := steps run
    simp only [exit,decide_eq_true_eq] at done ⊢
    rw [sizeProj,show cap q q.source = 21 by simp [cap]]
    exact ⟨done.1,by rw [← done.2]; change s.i = min s.i 21; omega⟩
  simp only [finish,Bool.not_true,Bool.false_or,resetOK,decide_eq_true_eq,sizeProj] at ok
  simp only [resetOK,decide_eq_true_eq]
  refine ⟨?_,ok.2⟩
  rcases ok.1 with eq | bound
  · exact .inl eq
  · right
    change min (len s (ref s q.readB)) (cap q (ref s q.readB)) ≤ initLen q (ref s q.readB) at bound
    have := unsaturate size (ref s q.readB)
    omega

theorem resetValues {q k s nodes dst late} (small : q.threshold < 21) (size : q.size < 21)
    (yes : resetGate q k dst late nodes = true)
    (run : Actual q k s) (done : exit q s = true) (calls : Nat) :
    ∀ x ∈ result q k dst late s calls, x = Tag.token := by
  have ok := resetSound small size yes run done
  simp only [resetOK,decide_eq_true_eq] at ok
  have no : (late && target k s == ref s q.readB) = false := by
    rcases ok.2 with e | ne
    · simp [e]
    · simp [ne]
  simp only [result,no,Bool.false_eq_true,↓reduceIte]
  split
  · simp [applyEdit,span,Sigfactory.ArrayGap.splice,tag]
  next ne =>
    have z := Nat.sub_eq_zero_of_le (ok.1.resolve_left ne)
    simp [before,observed,input,z,batch]

#print axioms resetValues
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

-- Every local rejection on a reachable exit has a concrete witness
-- with zero deliveries (untouched dirty buffer) or one (late append).
theorem rejected {q k dst late s} (bad : resetOK q k dst late s = false) :
    ∃ n : Nat, n ≤ 1 ∧ Tag.external ∈ result q k dst late s n := by
  by_cases h : late = true ∧ target k s = ref s q.readB
  · refine ⟨1,by decide,?_⟩
    simp [result,h.1,h.2,batch,applyEdit,span,Sigfactory.ArrayGap.splice,tag]
  · have alt : late = false ∨ target k s ≠ ref s q.readB := by
      cases late <;> simp_all
    have inv : ref s dst ≠ ref s q.readB ∧ initLen q (ref s q.readB) < len s (ref s q.readB) := by
      simpa [resetOK,alt] using bad
    refine ⟨0,by decide,?_⟩
    have nz : len s (ref s q.readB) - initLen q (ref s q.readB) ≠ 0 :=
      Nat.ne_of_gt (Nat.sub_pos_of_lt inv.2)
    simp [result,inv.1,observed,before,input,pushes,h,nz]

#print axioms rejected
end Mutable.Interval.Poll
