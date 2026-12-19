import ClosureFilter
namespace OwnerEffects
open OwnerClosure ClosureFilter Bundle
abbrev Link := String × String
structure Scenario where
  name : String
  nodes : List Node
  actual : List Member
  taint : List String
  deriving Lean.FromJson
structure Suite where
  calls : List Link
  reads : List Link
  writes : List Link
  cases : List Scenario
  deriving Lean.FromJson

def linked (ns : List Node) (pair : Link) :=
  ns.any fun n => n.key == pair.1 && n.deps.contains pair.2

def respects (ns : List Node) (links : List Link) (taint : List String) :=
  OwnerClosure.valid ns && links.all (linked ns) &&
    ns.all (fun n => !(taint.contains n.key && n.live))

inductive Reaches (links : List Link) : String → String → Prop where
  | here : Reaches links k k
  | step : (k,d) ∈ links → Reaches links d x → Reaches links k x

theorem protectedRead (ok : respects ns links taint = true)
    (start : kept ns k) (path : Reaches links k x) : x ∉ taint ∧ kept ns x := by
  obtain ⟨ok',safe⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨valid,edges⟩ := Bool.and_eq_true_iff.mp ok'
  induction path with
  | here =>
    refine ⟨?_,start⟩
    obtain ⟨n,mem,rfl,yes⟩ := start
    have live := (sound valid n mem ⟨n,mem,rfl,yes⟩).1
    have h := List.all_eq_true.mp safe n mem
    simpa [live] using h
  | @step k d x edge _ ih =>
    have h := List.all_eq_true.mp edges (k,d) edge
    simp [linked] at h
    obtain ⟨n,mem,eq,dep⟩ := h
    rw [← eq] at start
    obtain ⟨m,_,key,yes⟩ := (sound valid n mem start).2 d dep
    exact ih (key ▸ yes)

theorem outputSafe {s : Scenario} {m : Member} (ok : respects s.nodes links s.taint = true)
    (check : accepted s.nodes original s.actual = true)
    (row : m ∈ s.actual) (search : m.owner = "::Search")
    (path : Reaches links m.name x) : x ∉ s.taint := by
  have yes := ((exactRows check m).mp row).2.resolve_left (by simp [search])
  exact (protectedRead ok yes path).1
#print axioms outputSafe
end OwnerEffects

open OwnerEffects
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "effects_graph.json")) >>= Lean.fromJson? (α := Suite))
  let original ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "bundle.json")) >>= Lean.fromJson? (α := Input))
  unless suite.cases.length == 14 && Bundle.valid original.parts original.output do throw (IO.userError "inventory")
  for s in suite.cases do
    unless respects s.nodes (suite.calls ++ suite.reads ++ suite.writes) s.taint &&
      ClosureFilter.accepted s.nodes original.output s.actual do throw (IO.userError s.name)
    for pair in suite.calls ++ suite.reads ++ suite.writes do
      let dropped := s.nodes.map fun n =>
        if n.key == pair.1 then {n with deps := n.deps.filter (· != pair.2)} else n
      if respects dropped (suite.calls ++ suite.reads ++ suite.writes) s.taint then
        throw (IO.userError "missing edge")
