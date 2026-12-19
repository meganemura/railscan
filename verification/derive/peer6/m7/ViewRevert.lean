import WholeCore
open Whole
namespace ViewRevert

structure Choice where
  base : Entry
  added : Entry
  needs : List Nat
  deriving Lean.FromJson

def pick (live : List Nat) (c : Choice) :=
  if c.needs.all (live.contains ·) then c.added else c.base

theorem stale (missing : k ∈ c.needs) (lost : k ∉ live) :
    pick live c = c.base := by
  have no : ¬ c.needs.all (live.contains ·) = true := by
    intro h
    exact lost (List.contains_iff_mem.mp (List.all_eq_true.mp h k missing))
  exact ite_eq_right no

theorem checked {cs : List Choice} {live : List Nat} {Safe : Entry → Prop}
    (base : ∀ c ∈ cs, Safe c.base)
    (better : ∀ c ∈ cs, (∀ k ∈ c.needs, k ∈ live) → Safe c.added)
    (exactRead : check (cs.map (pick live)) decoded = true) :
    ∀ e ∈ decoded, Safe e := by
  refine transport (Safe := Safe) exactRead ?_
  intro e h
  obtain ⟨c,mem,rfl⟩ := List.mem_map.mp h
  unfold pick
  split
  next yes =>
    exact better c mem fun k hk => List.contains_iff_mem.mp (List.all_eq_true.mp yes k hk)
  next => exact base c mem

#print axioms checked
#print axioms stale
end ViewRevert

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (cs,reads) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List ViewRevert.Choice × List (List Nat × List Entry)))
  IO.println (Lean.toJson (reads.map fun (live,ds) =>
    check (cs.map (ViewRevert.pick live)) ds)).compress
