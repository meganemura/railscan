import Reentry
import Prior
import Std

namespace Mutable.Interval.Poll

structure Node where
  i : Nat
  pc : Nat
  b : Bool
  aLen : Nat
  bLen : Nat
  deriving DecidableEq, Hashable, Repr

def ref (s : Node) (name : Bool) := name && s.b
def len (s : Node) (b : Bool) := if b then s.bLen else s.aLen
def initLen (q : Probe) (b : Bool) := if b then 1 else q.size
def cap (q : Probe) (b : Bool) :=
  if b = q.source then 21 else max (initLen q b) q.threshold + 1

def project (q : Probe) (s : Node) :=
  {s with aLen := min s.aLen (cap q false), bLen := min s.bLen (cap q true)}

def exit (q : Probe) (s : Node) :=
  decide (s.pc = 0 ∧ s.i = len s q.source)

def limit (s : Node) := decide (s.pc = 0 ∧ 20 ≤ s.i)

def advance (s : Node) : Node :=
  let pc := (s.pc+1)%4
  {s with pc, i := if pc = 0 then s.i+1 else s.i}

def bump (s : Node) (b : Bool) : Node :=
  if b then {s with bLen := s.bLen+1} else {s with aLen := s.aLen+1}

-- Both resumption and a callback returning to the same poll are possible.
def next (q : Probe) (k : Nat) (s : Node) : List Node :=
  if exit q s || limit s then []
  else if s.pc = (if q.early then 1 else 2) then
    [{advance s with b := ref s q.bindB}]
  else if s.pc = (if q.early then 3 else 0) then
    [if len s (ref s q.guardB) = q.threshold then bump (advance s) (ref s q.dest) else advance s]
  else [advance s,bump s (if k = 0 then false else if k = 1 then true else s.b)]

def root (q : Probe) : Node := ⟨0,0,true,q.size,1⟩

def closed (q : Probe) (k : Nat) (nodes : List Node) :=
  let bank := Std.HashSet.ofList nodes
  bank.contains (root q) && nodes.all fun s =>
    (next q k s).all fun t => bank.contains (project q t)

-- Exit lengths at a saturation boundary are lower bounds only.
def okEnd (q : Probe) (width : Option Nat) (s : Node) :=
  let b := ref s q.readB
  let n := len s b
  match width with
  | none => true -- full replace
  | some r => decide (n < cap q b ∧ (n ≤ initLen q b ∨ n ≤ r))

def passes (q : Probe) (w : Option Nat) (nodes : List Node) :=
  nodes.any (exit q) &&
    nodes.all fun s => if exit q s then okEnd q w s else !limit s

inductive Reached (q : Probe) (k : Nat) : Node → Prop where
  | start : Reached q k (root q)
  | step : Reached q k s → t ∈ next q k s → Reached q k (project q t)

theorem inside {q k nodes s} (h : closed q k nodes = true) (r : Reached q k s) :
    s ∈ nodes := by
  simp only [closed,Bool.and_eq_true_iff,Std.HashSet.contains_iff_mem,
    Std.HashSet.mem_ofList,List.contains_iff_mem,List.all_eq_true] at h
  induction r with
  | start => exact h.1
  | step _ edge ih => exact h.2 _ ih _ edge

theorem allowed {q k nodes s w} (h : closed q k nodes = true)
    (ok : passes q w nodes = true) (r : Reached q k s) :
    (if exit q s then okEnd q w s else !limit s) = true :=
  List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 _ (inside h r)

#print axioms allowed
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll

theorem sizeProj (q : Probe) (s : Node) (b : Bool) :
    len (project q s) b = min (len s b) (cap q b) := by
  cases b <;> rfl

theorem sameStop (q : Probe) (s : Node) :
    (exit q (project q s) || limit (project q s)) = (exit q s || limit s) := by
  have eq : cap q q.source = 21 := by simp [cap]
  simp only [exit,limit,sizeProj,eq]
  change (decide (s.pc = 0 ∧ s.i = min (len s q.source) 21) ||
    decide (s.pc = 0 ∧ 20 ≤ s.i)) = _
  apply Bool.eq_iff_iff.mpr
  simp only [Bool.or_eq_true, decide_eq_true_eq]
  omega

theorem sameGuard {q : Probe} (small : q.threshold < 21) (s : Node) :
    len (project q s) (ref (project q s) q.guardB) = q.threshold ↔
    len s (ref s q.guardB) = q.threshold := by
  rw [sizeProj]
  have gt : ∀ b, q.threshold < cap q b := by
    intro b
    unfold cap
    split <;> omega
  change min (len s (ref s q.guardB)) (cap q (ref s q.guardB)) = _ ↔ _
  have := gt (ref s q.guardB)
  omega

theorem bumpProj (q : Probe) (s : Node) (b : Bool) :
    project q (bump (project q s) b) = project q (bump s b) := by
  cases b <;> simp [project,bump] <;> omega

theorem idem (q : Probe) (s : Node) : project q (project q s) = project q s := by
  simp [project]

theorem simulation {q : Probe} (small : q.threshold < 21) (k : Nat) (s : Node) :
    (next q k (project q s)).map (project q) = (next q k s).map (project q) := by
  have adv : advance (project q s) = project q (advance s) := rfl
  have pc : (project q s).pc = s.pc := rfl
  have bind : {advance (project q s) with b := ref (project q s) q.bindB} =
      project q {advance s with b := ref s q.bindB} := rfl
  simp only [next,sameStop,pc,sameGuard small]
  split
  · rfl
  by_cases h : s.pc = (if q.early then 1 else 2)
  · simp only [ite_eq_left h,bind,List.map_cons,List.map_nil,idem]
  simp only [ite_eq_right h]
  by_cases g : s.pc = (if q.early then 3 else 0)
  · simp only [ite_eq_left g]
    split <;> simp only [List.map_cons,List.map_nil,adv]
    · exact congrArg (· :: []) (bumpProj q (advance s) (ref s q.dest))
    · rw [idem]
  · simp only [ite_eq_right g,List.map_cons,List.map_nil,adv,idem,bumpProj]
    rfl

inductive Actual (q : Probe) (k : Nat) : Node → Prop where
  | start : Actual q k (root q)
  | step : Actual q k s → t ∈ next q k s → Actual q k t

theorem refine {q : Probe} {s k} (small : q.threshold < 21) (size : q.size < 21)
    (run : Actual q k s) : Reached q k (project q s) := by
  induction run with
  | start =>
    have eq : project q (root q) = root q := by
      simp [project,root,cap,initLen]
      split <;> split <;> omega
    rw [eq]
    exact .start
  | @step s t _ edge ih =>
    have mem := List.mem_map_of_mem (f := project q) edge
    rw [← simulation small] at mem
    obtain ⟨u,hu,e⟩ := List.mem_map.mp mem
    rw [← e]
    exact .step ih hu

#print axioms refine
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

theorem steps {q k s} (run : Actual q k s) :
    s.i < 20 ∨ (s.i = 20 ∧ s.pc = 0) := by
  induction run with
  | start => exact .inl (by simp [root])
  | @step s t _ edge ih =>
    have lt : s.i < 20 := by
      rcases ih with h | ⟨h,p⟩
      · exact h
      · simp [next,limit,h,p] at edge
    have adv : (advance s).i < 20 ∨ ((advance s).i = 20 ∧ (advance s).pc = 0) := by
      simp only [advance]
      split <;> omega
    unfold next at edge
    generalize (if q.early then 1 else 2 : Nat) = j at edge
    generalize (if q.early then 3 else 0 : Nat) = l at edge
    split at edge
    · contradiction
    split at edge
    · simp only [List.mem_singleton] at edge
      subst t; exact adv
    split at edge
    · simp only [List.mem_singleton] at edge
      subst t
      split
      · unfold bump; split <;> exact adv
      · exact adv
    · simp only [List.mem_cons,List.not_mem_nil,or_false] at edge
      rcases edge with rfl | rfl
      · exact adv
      · have bi : ∀ b, (bump s b).i = s.i := by intro b; cases b <;> rfl
        exact .inl (by rw [bi]; exact lt)

def observed (q : Probe) (s : Node) :=
  let b := ref s q.readB
  input (initLen q b) (len s b) 0

theorem concrete {q k s nodes w} (small : q.threshold < 21) (size : q.size < 21)
    (h : closed q k nodes = true) (ok : passes q (some w) nodes = true)
    (run : Actual q k s) (done : exit q s = true) :
    let b := ref s q.readB
    len s b ≤ initLen q b ∨ len s b ≤ w := by
  have yes := allowed h ok (refine small size run)
  have finish : exit q (project q s) = true := by
    have bound := steps run
    simp only [exit,decide_eq_true_eq] at done ⊢
    rw [sizeProj,show cap q q.source = 21 by simp [cap]]
    exact ⟨done.1,by rw [← done.2]; change s.i = min s.i 21; omega⟩
  rw [ite_eq_left finish] at yes
  simp only [okEnd,sizeProj,decide_eq_true_eq] at yes
  change min (len s (ref s q.readB)) (cap q (ref s q.readB)) < cap q (ref s q.readB) ∧
    (min (len s (ref s q.readB)) (cap q (ref s q.readB)) ≤ initLen q (ref s q.readB) ∨
     min (len s (ref s q.readB)) (cap q (ref s q.readB)) ≤ w) at yes
  dsimp only
  omega

#print axioms concrete
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

-- Require one actual terminating witness independently of graph membership.
def witness (q : Probe) (k : Nat) (s : Node) : Nat → Bool
  | 0 => exit q s
  | n+1 =>
    match next q k s with
    | [] => exit q s
    | t::_ => witness q k t n

theorem inhabited {q k s n} (run : Actual q k s) (yes : witness q k s n = true) :
    ∃ u, Actual q k u ∧ exit q u = true := by
  induction n generalizing s with
  | zero => exact ⟨s,run,yes⟩
  | succ n ih =>
    rw [witness] at yes
    cases h : next q k s with
    | nil => exact ⟨s,run,by simpa [h] using yes⟩
    | cons t ts => exact ih (Actual.step run (t := t) (by simp [h])) (by simpa [h] using yes)

def classify (q : Probe) (k : Nat) (nodes : List Node) (w : Option Nat) :=
  closed q k nodes && witness q k (root q) 81 && passes q w nodes

theorem cleanExit {q k s nodes w} (small : q.threshold < 21) (size : q.size < 21)
    (yes : classify q k nodes (some w) = true)
    (run : Actual q k s) (done : exit q s = true) :
    let b := ref s q.readB
    let p := input (initLen q b) (len s b) w
    after p ≠ [] ∧ ∀ x ∈ after p, x = Tag.token := by
  obtain ⟨first,ok⟩ := Bool.and_eq_true_iff.mp yes
  have disj := concrete small size (Bool.and_eq_true_iff.mp first).1 ok run done
  dsimp only at disj ⊢
  constructor
  · simp [input,after,applyEdit,span,Sigfactory.ArrayGap.splice]
  rw [preserveTail]
  refine ⟨by simp [input],?_⟩
  dsimp only [input,before]
  rw [pushes]
  generalize initLen q (ref s q.readB) = a at *
  generalize len s (ref s q.readB) = n at *
  rcases disj with no | erased
  · have zero : n - a = 0 := by omega
    simp [zero,List.drop_replicate]
  · by_cases no : n ≤ a
    · simp [Nat.sub_eq_zero_of_le no,List.drop_replicate]
    · have bound : (List.replicate a Tag.token ++ List.replicate (n-a) Tag.external).length ≤ w := by
        simp; omega
      simp [List.drop_eq_nil_of_le bound]

#print axioms cleanExit
end Mutable.Interval.Poll

namespace Mutable.Interval.Poll
open Observer

-- No blocked state may be used as a normal exit, even for replace.
theorem noCut {q k s nodes w} (small : q.threshold < 21) (size : q.size < 21)
    (yes : classify q k nodes w = true)
    (run : Actual q k s) (budget : limit s = true) : exit q s = true := by
  obtain ⟨first,ok⟩ := Bool.and_eq_true_iff.mp yes
  have h := allowed (Bool.and_eq_true_iff.mp first).1 ok (refine small size run)
  have same : limit (project q s) = true := budget
  split at h
  next e =>
    simp only [exit,decide_eq_true_eq] at e ⊢
    rw [sizeProj,show cap q q.source = 21 by simp [cap]] at e
    change s.pc = 0 ∧ s.i = min (len s q.source) 21 at e
    have bound := steps run
    exact ⟨e.1,by omega⟩
  next => simp [same] at h

theorem renameExit {q k s nodes w v n id src dest} {sites : Fin n → Flow.Site}
    (small : q.threshold < 21) (size : q.size < 21)
    (yes : classify q k nodes (some w) = true)
    (run : Actual q k s) (done : exit q s = true)
    (seen : v ∈ after (input (initLen q (ref s q.readB)) (len s (ref s q.readB)) w))
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  have eq := (cleanExit small size yes run done).2 v seen
  subst v
  have good := edits.2.2 (loc .token)
  have hit := good.2.1.mp bound
  exact ⟨hit,good.1.symm.trans hit⟩

-- A saturated length of two can hide three or more elements.
def tiny : Probe := ⟨1,false,false,false,true,1,true,true⟩
example : project tiny ⟨1,0,true,1,3⟩ = ⟨1,0,true,1,2⟩ := by decide +kernel
example : okEnd tiny (some 2) ⟨1,0,true,1,2⟩ = false := by decide +kernel
example : closed tiny 1 [root tiny] ≠ true := by
  intro h
  have edge : advance (root tiny) ∈ next tiny 1 (root tiny) := by decide +kernel
  have mem := inside h (.step .start edge)
  exact (by decide +kernel : project tiny (advance (root tiny)) ∉ [root tiny]) mem

#print axioms noCut
#print axioms renameExit
end Mutable.Interval.Poll
