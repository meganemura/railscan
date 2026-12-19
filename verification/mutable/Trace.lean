import Recovery
import Iteration

namespace Mutable.Trace
open Observer

inductive Mode where
  | each | select | find
  deriving DecidableEq

abbrev Event := List Edit × Bool
abbrev Report := List Tag × List Tag

-- Result channel for find is a singleton, including nil on a miss.
def finish (m : Mode) (a : List Tag) : List Tag :=
  match m with
  | .each => a
  | .select => []
  | .find => [.nilValue]

def emit (m : Mode) (hit : Bool) (i : Nat) (post rest : List Tag) :=
  if m = .select ∧ hit then post[i]?.getD .nilValue :: rest else rest

inductive Run (m : Mode) : Nat → List Tag → List Event → List Tag → List Tag → Prop where
  | done : a[i]? = none → Run m i a [] [] (finish m a)
  | found : a[i]? = some x → m = .find → Run m i a [(es,true)] [x] [x]
  | more : a[i]? = some x → ¬(m = .find ∧ hit = true) →
      Run m (i+1) (batch es a) tail ys zs →
      Run m i a ((es,hit)::tail) (x::ys) (emit m hit i (batch es a) zs)

def replay (m : Mode) (i : Nat) (a : List Tag) : List Event → Option Report
  | [] => if a[i]? = none then some ([], finish m a) else none
  | (es,hit)::tail => do
    let x ← a[i]?
    if m = .find ∧ hit then
      if tail.isEmpty then some ([x],[x]) else none
    else
      let post := batch es a
      let (ys,zs) ← replay m (i+1) post tail
      some (x::ys, emit m hit i post zs)

theorem exactReplay {m i a events ys zs} (run : Run m i a events ys zs) :
    replay m i a events = some (ys,zs) := by
  induction run with
  | done h => simp [replay,h]
  | found h eq => simp [replay,h,eq]
  | more h cont _ ih => simp [replay,h,cont,ih]

def channel (result : Bool) (r : Report) := if result then r.2 else r.1

def accept (m : Mode) (a : List Tag) (events : List Event) (result : Bool) :=
  match replay m 0 a events with
  | none => false
  | some r => eligible (channel result r)

theorem typed {m a events result ys zs}
    (run : Run m 0 a events ys zs) (ok : accept m a events result = true) :
    channel result (ys,zs) ≠ [] ∧ ∀ x ∈ channel result (ys,zs), x = .token := by
  rw [accept, exactReplay run] at ok
  obtain ⟨live,all⟩ := Bool.and_eq_true_iff.mp ok
  refine ⟨?_, fun x hx => of_decide_eq_true (List.all_eq_true.mp all x hx)⟩
  intro empty
  simp [empty] at live

theorem rename {m a events result ys zs v n id src dest} {sites : Fin n → Flow.Site}
    (run : Run m 0 a events ys zs) (ok : accept m a events result = true)
    (seen : v ∈ channel result (ys,zs))
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  have eq := (typed run ok).2 v seen
  subst v
  have good := edits.2.2 (loc .token)
  have hit := good.2.1.mp bound
  exact ⟨hit,good.1.symm.trans hit⟩

#print axioms rename
end Mutable.Trace

namespace Mutable.Trace
open Observer

theorem reconstruct {m i a events ys zs}
    (ok : replay m i a events = some (ys,zs)) : Run m i a events ys zs := by
  induction events generalizing i a ys zs with
  | nil =>
    by_cases h : a[i]? = none
    · simp [replay,h] at ok
      obtain ⟨rfl,rfl⟩ := ok
      exact .done h
    · simp [replay,h] at ok
  | cons e tail ih =>
    obtain ⟨es,hit⟩ := e
    cases h : a[i]? with
    | none => simp [replay,h] at ok
    | some x =>
      by_cases stop : m = .find ∧ hit = true
      · cases tail with
        | nil =>
          simp [replay,h,stop] at ok
          obtain ⟨rfl,rfl⟩ := ok
          obtain ⟨rfl,rfl⟩ := stop
          exact .found h rfl
        | cons => simp [replay,h,stop] at ok
      · cases rec : replay m (i+1) (batch es a) tail with
        | none => simp [replay,h,stop,rec] at ok
        | some pair =>
          obtain ⟨u,w⟩ := pair
          simp [replay,h,stop,rec] at ok
          obtain ⟨rfl,rfl⟩ := ok
          exact .more h stop (ih rec)

end Mutable.Trace

namespace Mutable.Trace
open Observer

-- Coverage of actual executions by required is a separate premise.
-- Do not pre-filter by the initial type: overwritten slots may never yield.
abbrev Path := List Op × List Event

def gate (m : Mode) (result : Bool) (required submitted : List Path) :=
  decide (required ≠ [] ∧ required = submitted) &&
    submitted.all fun p => decide (Op.barrier ∉ p.1) && accept m (final p.1) p.2 result

theorem allPaths {m result required submitted p ys zs}
    (ok : gate m result required submitted = true) (path : p ∈ required)
    (run : Run m 0 (final p.1) p.2 ys zs) :
    Op.barrier ∉ p.1 ∧ channel result (ys,zs) ≠ [] ∧
      ∀ x ∈ channel result (ys,zs), x = .token := by
  obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨_,rfl⟩ := of_decide_eq_true eq
  obtain ⟨closed,yes⟩ := Bool.and_eq_true_iff.mp (List.all_eq_true.mp all p path)
  exact ⟨of_decide_eq_true closed, typed run yes⟩

def skipBad : Path := ([.edit false (.push .outside)], [([.pop 1],true)])
example : gate .each false [skipBad] [skipBad] = true := by decide +kernel
example : gate .each false [skipBad, ([],[])] [skipBad] = false := by decide +kernel
example : accept .select [.token] [([.pop 1],true)] false = true := by decide +kernel
example : accept .select [.token] [([.pop 1],true)] true = false := by decide +kernel
example : replay .each 0 [.token] [([.push .outside],true)] = none := by decide +kernel
example : replay .find 0 [.token,.token] [([],true),([],false)] = none := by decide +kernel
example : accept .find [.token] [([],false)] true = false := by decide +kernel

#print axioms reconstruct
#print axioms allPaths
end Mutable.Trace
