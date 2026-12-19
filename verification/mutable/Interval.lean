import Callback

namespace Mutable.Interval
open Observer

structure Snapshot where
  len : Nat
  ranges : List (Nat × Nat)
  exactSize : Bool
  unknown : Bool
  deriving DecidableEq, Repr

def covered (s : Snapshot) (i : Nat) :=
  s.ranges.any fun (lo,hi) => decide (lo ≤ i ∧ i < hi)

-- Reject stale lengths, bad endpoints and any disagreement in either direction.
def agrees (s : Snapshot) (a : List Tag) :=
  s.exactSize && !s.unknown && decide (s.len = a.length) &&
  s.ranges.all (fun (lo,hi) => decide (lo < hi ∧ hi ≤ s.len)) &&
  decide ((List.range a.length).map (covered s) = a.map (· != Tag.token))

structure Path where
  initial : List Tag
  rhs : List Edit
  width : Nat
  values : List Origin
  deriving DecidableEq

structure Evidence where
  pre : Snapshot
  post : Snapshot
  deriving DecidableEq, Repr

def before (p : Path) := batch p.rhs p.initial
def after (p : Path) := applyEdit (before p) (.splice 0 p.width p.values)

def valid (p : Path) (e : Evidence) :=
  agrees e.pre (before p) && agrees e.post (after p)

def clean (a : List Tag) := a.all fun x => decide (x = Tag.token)

theorem suffix (p : Path) :
    clean (after p) =
      (clean (p.values.map tag) && clean ((before p).drop p.width)) := by
  simp [clean,after,applyEdit,span,Sigfactory.ArrayGap.splice]

theorem checkedSize {s a} (h : agrees s a = true) : s.len = a.length := by
  simp only [agrees,Bool.and_eq_true_iff,decide_eq_true_eq] at h
  exact h.1.1.2

theorem full {p e} (ok : valid p e = true) (bound : e.pre.len ≤ p.width) :
    after p = p.values.map tag := by
  rw [checkedSize (Bool.and_eq_true_iff.mp ok).1] at bound
  exact (Trace.eraseIff _ _ _).mpr bound

-- Fail closed on a missing entry, unknown timing or exhausted budget.
inductive Entry where
  | stop
  | run (p : Path)
  deriving DecidableEq

def accept : Entry → Evidence → Bool
  | .stop, _ => false
  | .run p, e => valid p e && !(after p).isEmpty && e.post.ranges.isEmpty

theorem sound {p e} (ok : accept (.run p) e = true) :
    after p ≠ [] ∧ ∀ x ∈ after p, x = Tag.token := by
  simp only [accept,valid,agrees,Bool.and_eq_true_iff,decide_eq_true_eq,
    List.isEmpty_iff] at ok
  have mask := ok.1.1.2.2
  constructor
  · intro h
    simp [h] at ok
  · intro x hx
    have mem := List.mem_map_of_mem (f := fun t => t != Tag.token) hx
    rw [← mask] at mem
    obtain ⟨i,_,eq⟩ := List.mem_map.mp mem
    simpa [covered,ok.2] using eq

def gate (required : List Entry) (rows : List (Entry × Evidence)) :=
  !required.isEmpty && decide (required = rows.map Prod.fst) &&
    rows.all fun (entry, e) => accept entry e

theorem allPaths {required rows} (ok : gate required rows = true) {entry}
    (path : entry ∈ required) :
    ∃ p, entry = .run p ∧ after p ≠ [] ∧ ∀ x ∈ after p, x = Tag.token := by
  obtain ⟨head, all⟩ := Bool.and_eq_true_iff.mp ok
  rw [of_decide_eq_true (Bool.and_eq_true_iff.mp head).2] at path
  obtain ⟨⟨v,e⟩,mem,rfl⟩ := List.mem_map.mp path
  have h := List.all_eq_true.mp all (v,e) mem
  cases v with
  | stop => contradiction
  | run p => exact ⟨p,rfl,sound h⟩

#print axioms allPaths
end Mutable.Interval
