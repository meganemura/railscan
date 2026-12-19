import ManyDeps
import ManyGraph
namespace GraphDeps
open ManyDeps AssocDeps AssocMany ManyGraph

def column (owner field : String) := "routeColumn:" ++ owner ++ "." ++ field

def required (owner : String) : List Hop → List String
  | [] => [column owner "id"]
  | (dest,fk,pk)::rest =>
      column owner fk :: column dest pk :: required dest rest

def supports (live : String → Bool) (cols : Columns) :=
  cols.filter fun (c,k) => live (column c k)

theorem retains (valid : Route cols owner path target)
    (need : ∀ x ∈ required owner path, live x = true) :
    Route (supports live cols) owner path target ∧ live (column target "id") = true := by
  induction valid with
  | start => exact ⟨.start,need _ (by simp [required])⟩
  | step fk pk _ ih =>
    obtain ⟨route,last⟩ := ih (fun x m => need x (by simp [required,m]))
    exact ⟨.step (List.mem_filter.mpr ⟨fk,need _ (by simp [required])⟩)
      (List.mem_filter.mpr ⟨pk,need _ (by simp [required])⟩) route,last⟩

def extended (i : Nat) (r : Row) (m : Method) : Rule :=
  let site := r.owner ++ "#" ++ r.name
  let orig := rule i site m
  {orig with need := orig.need ++ ["route:" ++ site] ++ required r.owner r.chain.reverse}

theorem checked (ok : eligible cols r = true)
    (on : active live (extended i r m) = true)
    (exec : Run r.target (facts live (r.owner ++ "#" ++ r.name)) m v) :
    eligible (supports live cols) r = true ∧ valid r.target m v := by
  simp only [active,extended,List.all_append,Bool.and_eq_true] at on
  have result := admitted (site := r.owner ++ "#" ++ r.name) (i := i) on.1.1 exec
  simp [eligible,route] at ok ⊢
  obtain ⟨path,last⟩ := retains ok.2 (List.all_eq_true.mp on.2)
  exact ⟨⟨⟨ok.1.1,List.mem_filter.mpr ⟨ok.1.2,last⟩⟩,path⟩,result⟩
#print axioms checked
end GraphDeps
open GraphDeps AssocDeps AssocMany ManyGraph
def graphRules (args : List String) : IO (List Rule) := do
  let dir := args.head! ++ "/"
  let load (α : Type) [Lean.FromJson α] (n : String) : IO α := do
    IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ n ++ ".json")) >>= Lean.fromJson?)
  let prior ← collectionRules (← load (List Rule) "assoc_rules")
    (← load (List Fact) "many") (← load (List ExtraProxy.Entry) "many_proxy")
  let graph ← load (List Row) "many_graph"
  let cols ← load Columns "many_columns"
  let mut extra := #[]
  for r in graph do
    unless eligible cols r do throw (IO.userError r.name)
    for m in [Method.write,.ids,.writeIds] do
      extra := extra.push (extended (964 + extra.size) r m)
  return prior ++ extra.toList

def main (args : List String) : IO Unit := do
  let rs ← graphRules args
  let dir := args.head! ++ "/"
  let load (α : Type) [Lean.FromJson α] (n : String) : IO α := do
    IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ n ++ ".json")) >>= Lean.fromJson?)
  let tests ← load (List (List String × List Nat)) "graph_tests"
  let mut out := #[]
  for (cut,lost) in tests do
    let some ks := replay rs (fun k => !cut.contains k) | throw (IO.userError "order")
    let absent := (List.range 1042).filter (fun i => !ks.contains i)
    unless absent == lost && ks.length + lost.length == 1042 do throw (IO.userError s!"mismatch {cut}")
    out := out.push absent
  IO.FS.writeFile (dir ++ "graph_lost.json") (Lean.toJson out).compress
  IO.println s!"{tests.length} closures"
