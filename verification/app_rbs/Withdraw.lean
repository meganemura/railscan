import Minimality
import Lean.Data.Json
namespace AppRBS.Withdraw

structure Row where
  deps : List Nat
  gaps : List Nat
  deriving Lean.FromJson

def row (rs : Array Row) (i : Nat) := rs[i]?.getD ⟨[],[]⟩

-- Leaves are numbered 0..leaves-1. Require a topological witness;
-- a cycle cannot certify its own absence of gaps.
def test (rs : Array Row) (leaves i : Nat) :=
  let r := row rs i
  (if i < leaves then r.deps.isEmpty && r.gaps == [i] else
    !r.deps.isEmpty && r.deps.all (· < i) &&
    r.gaps.all (fun v => r.deps.any (fun j => (row rs j).gaps.contains v)) &&
    r.deps.all (fun j => (row rs j).gaps.all (fun v => r.gaps.contains v)))

def verify (rs : Array Row) (leaves : Nat) :=
  decide (0 < leaves ∧ leaves < rs.size) && (List.range rs.size).all (test rs leaves)

def seed (leaves i v : Nat) := i < leaves ∧ v = i
def edge (rs : Array Row) (i j : Nat) := j ∈ (row rs i).deps

theorem exactGaps {rs leaves} (ok : verify rs leaves = true)
    {i v} (hi : i < rs.size) :
    v ∈ (row rs i).gaps ↔ FormalOrigins.Reaches (seed leaves) (edge rs) i v := by
  have spec (k) (hk : k < rs.size) := List.all_eq_true.mp
    (Bool.and_eq_true_iff.mp ok).2 k (List.mem_range.mpr hk)
  apply FormalOrigins.exact_origin (domain := (· < rs.size))
    (claim := fun s x => x ∈ (row rs s).gaps) (rank := fun s _ => s) _ hi
  constructor
  · intro s t hs e
    have h := spec s hs
    unfold edge at e
    by_cases l : s < leaves
    · simp [test,l] at h
      simp [h.1] at e
    · simp [test,l,List.all_eq_true] at h
      exact Nat.lt_trans (h.1.1.2 t e) hs
  · intro s x hs hx
    have h := spec s hs
    simp [test,hx.1] at h
    simp [h.2,hx.2]
  · intro s t x hs e mem
    have h := spec s hs
    unfold edge at e
    by_cases l : s < leaves
    · simp [test,l] at h
      simp [h.1] at e
    · simp [test,l,List.all_eq_true] at h
      exact h.2 t e x mem
  · intro s x hs mem
    have h := spec s hs
    by_cases l : s < leaves
    · simp [test,l] at h
      simp [h.2] at mem
      exact .inl ⟨l,mem⟩
    · simp [test,l,List.all_eq_true,List.any_eq_true] at h
      obtain ⟨t,e,m⟩ := h.1.2 x mem
      exact .inr ⟨t,e,m,h.1.1.2 t e⟩

#print axioms exactGaps

-- A fact must still be valid in the current snapshot. An arbitrary
-- subset may be revoked; the relation below is not a single-fault test.
def ready (rs : Array Row) (i : Nat) (valid : Nat → Bool) :=
  decide (i < rs.size) && (row rs i).gaps.all valid

theorem current {rs n} (cert : verify rs n = true) {i} (inside : i < rs.size)
    (valid : Nat → Bool) :
    ready rs i valid = true ↔
      ∀ k, FormalOrigins.Reaches (seed n) (edge rs) i k → valid k = true := by
  simp only [ready, Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true]
  simp only [inside, true_and, ← exactGaps cert inside]

def separation (rs : Array Row) (n : Nat) (indices : List Nat) : Bool :=
  match indices with
  | [recv, edit, whole, strategy, dest, scope] =>
    let allow := fun (missing : Nat) (i : Nat) => ready rs i (· != missing)
    [recv,edit,whole].all (fun i => decide (n ≤ i) && ready rs i (fun _ => true) &&
      !ready rs i (fun _ => false) && !allow strategy i) &&
    [strategy,dest,scope].all (· < n) &&
    [scope,dest].all (fun k => allow k recv && !allow k edit && !allow k whole)
  | _ => false

#print axioms current
end AppRBS.Withdraw

open Lean AppRBS.Withdraw
def readGraph (file : String) : IO (Nat × Array Row) := do
  let j ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  IO.ofExcept (fromJson? j)

def main (args : List String) : IO Unit := do
  let file :: negatives := args | throw (IO.userError "expected graph")
  let (n,rs) ← readGraph file
  unless verify rs n do throw (IO.userError "invalid dependency certificate")
  IO.println s!"{n} leaves, {rs.size - n} conclusions"
  let j ← IO.ofExcept (Json.parse (← IO.FS.readFile (file ++ ".sites")))
  let sites ← IO.ofExcept (fromJson? (α := List (List Nat)) j)
  unless sites.length == 5 && sites.all (separation rs n) do throw (IO.userError "bad separation")
  for bad in negatives do
    let (m,rows) ← readGraph bad
    if verify rows m then throw (IO.userError "accepted corrupted graph")
