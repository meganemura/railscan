import HookCore
import PruneCore
open AliasDispatch HookImpact StatusBindings StatusClosure StatusExact StatusPrune

namespace HookCallers
-- Narrow scope to the callers grounded in the checked persistence
-- portfolio. Uncovered recipes are disabled, not silently retained.
def restrict (b : Bundle) (t : Table) (ops : List Op) : Bundle :=
  let survive := t.candidates.filter fun q =>
    ready t listed q && valid (fun k =>
      if (t.candidates.flatMap Candidate.hosts).contains k then some k else none) ops q
  {b with rows := b.rows.zipIdx.map fun (c,i) =>
    if survive.any (fun q => b.keys[i]? == some q.key) then c else {c with active := []}}

def kept (b : Bundle) (g : List Node) :=
  iterate b g (g.map Node.key) (g.length+1)

theorem safety (unq : unique g = true)
    (run : Trace (restrict b t ops) g n x) (mem : n ∈ g)
    (live : n.key ∈ kept (restrict b t ops) g) : GeneratedStatus.denotes n.result x := by
  have c := greatest (total (restrict b t ops) g (g.map Node.key))
  simp only [List.length_map] at c
  exact StatusClosure.sound unq c.2.1 run mem live

#print axioms safety
end HookCallers
open HookCallers

def main (args : List String) : IO Unit := do
  let read := fun i => IO.FS.readFile (args.drop i).head!
  let b ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := Bundle))
  let g ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := List Node))
  let t ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := Table))
  let ts ← IO.ofExcept (Lean.Json.parse (← read 3) >>= Lean.fromJson? (α := List Trial))
  let ops := [[]] ++ ts.map Trial.ops ++ [[.copy "A" "Leaf",.edit "A" (some "save!")]]
  let rows := ops.map fun os => kept (HookCallers.restrict b t os) g
  unless unique g && rows.head!.length == 10 && rows.getLast!.length == 7 do
    throw (IO.userError "bad graph")
  IO.println (Lean.toJson rows).compress
