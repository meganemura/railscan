import AliasDispatch
import BindingsCore
open AliasDispatch StatusBindings
namespace HookImpact

def members (q : Candidate) :=
  calls q.name ++ ["create_or_update","with_transaction_returning_status",
    "implicit_persistence_transaction"] ++
  (if q.name == "toggle!" then ["update_attribute"] else [])

def valid (e : Env) (ops : List Op) (q : Candidate) :=
  q.hosts.all fun h => (members q).all fun name => retains e ops ⟨h,name⟩

theorem unchanged (h : represents e a) (run : Steps a w ops a' v)
    (ok : valid e ops q = true) (host : k ∈ q.hosts) (member : n ∈ members q) :
    a k = k ∧ a' k = k ∧ w ⟨k,n⟩ = v ⟨k,n⟩ :=
  retained h run (List.all_eq_true.mp (List.all_eq_true.mp ok k host) n member)

structure Trial where
  ops : List Op
  lost : List String
  deriving Lean.FromJson

def keys (t : Table) (p : Body → Bool) (ops : List Op) :=
  let hosts := t.candidates.flatMap Candidate.hosts
  let env : Env := fun k => if hosts.contains k then some k else none
  (t.candidates.filter fun q => ready t p q && !valid env ops q).map Candidate.key

#print axioms unchanged
end HookImpact
open HookImpact

def main (args : List String) : IO Unit := do
  let t ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Table))
  let ts ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Trial))
  unless !ts.isEmpty && ts.all (fun x => keys t aligned x.ops == x.lost) do
    throw (IO.userError "mismatched withdrawal")
  IO.println (ts.map fun x => (x.lost.length,(keys t listed x.ops).length))
