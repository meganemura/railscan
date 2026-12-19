import SatCore
import EntryJoin
open Saturation EntryJoin
namespace LinkedEntry
structure Link where
  groups : List Nat
  cert : Cert
  deriving Lean.FromJson

def passes (xs : List Nat) (live : List String) (link : Link) :=
  link.groups.all (fun i => decide (i ∈ xs)) && check live link.cert

theorem valid (ok : validate rules xs = true) :
    passes xs live link = true ↔
    (∀ i ∈ link.groups, ∀ P, Closed rules P → P i) ∧ check live link.cert = true := by
  simp only [passes, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq, traceExact ok]

theorem cut {link : Link} (ok : validate rules xs = true) (missing : i ∈ link.groups)
    (closed : Closed rules P) (lost : ¬ P i) : passes xs live link = false := by
  cases h : passes xs live link with
  | false => rfl
  | true => exact False.elim (lost (((valid ok).mp h).1 i missing P closed))
#print axioms valid
#print axioms cut
end LinkedEntry

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let (live, links, traces) ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List String × List LinkedEntry.Link × List (List Nat)))
  IO.println (Lean.toJson (traces.map fun xs => links.map (LinkedEntry.passes xs live))).compress
