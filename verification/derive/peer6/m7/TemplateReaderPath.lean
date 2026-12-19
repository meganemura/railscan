import TemplateCore
open TemplateArgs
namespace TemplateReaderPath
structure Edge where
  src : String
  op : String
  dst : List String
  deriving Lean.FromJson
structure Path where
  src : String
  ops : List String
  deriving Lean.FromJson
structure Check where
  idx : Nat
  paths : List Path
  deriving Lean.FromJson
structure Bundle where
  calls : List Call
  flags : List Bool
  edges : List Edge
  checks : List Check
  deriving Lean.FromJson

def next (es : List Edge) (xs : List String) (k : String) :=
  (es.filter fun e => xs.contains e.src && e.op == k).flatMap Edge.dst

def infer (es : List Edge) (xs : List String) : List String → List String
  | [] => xs
  | k::ks => infer es (next es xs k) ks

inductive Run (es : List Edge) : String → List String → String → Prop where
  | stop : Run es v [] v
  | send : e ∈ es → t ∈ e.dst → Run es t ks v → Run es e.src (e.op::ks) v

theorem reaches (run : Run es x ks v) (mem : x ∈ xs) : v ∈ infer es xs ks := by
  induction run generalizing xs with
  | stop => exact mem
  | @send e t ks v he ht _ ih =>
    apply ih
    exact List.mem_flatMap.mpr ⟨e, List.mem_filter.mpr ⟨he,by simp [mem]⟩,ht⟩

def outputs (es : List Edge) (ps : List Path) :=
  ps.flatMap fun p => infer es [p.src] p.ops

def enrich (c : Call) (es : List Edge) (ps : List Path) : Call :=
  {c with actual := [⟨"0",outputs es ps⟩]}

theorem delivered (ok : live f (enrich c es ps) = true)
    (path : p ∈ ps) (run : Run es p.src p.ops v) :
    ∃ a ∈ c.formal, "0" = a.key ∧ v ∈ a.tags := by
  apply admitted (a := ⟨"0",outputs es ps⟩) ok (by simp [enrich])
  exact List.mem_flatMap.mpr ⟨p,path,reaches run (by simp)⟩

def covered (es : List Edge) (xs : List String) : List String → Bool
  | [] => !xs.isEmpty
  | k::ks => xs.all (fun x => x == "nil" || es.any fun e =>
      e.src == x && e.op == k && !e.dst.isEmpty) && covered es (next es xs k) ks

def accept (f : BoundRead.File) (b : Bundle) (q : Check) :=
  match b.calls[q.idx]? with
  | none => false
  | some c => q.paths.all (fun p => covered b.edges [p.src] p.ops) &&
      live f (enrich c b.edges q.paths)
#print axioms delivered
end TemplateReaderPath
open TemplateReaderPath
def main (args : List String) : IO Unit := do
  let read := fun (i : Nat) => IO.FS.readFile (System.FilePath.mk (args.drop i).head!)
  let f ← IO.ofExcept (Lean.Json.parse (← read 0) >>= Lean.fromJson? (α := BoundRead.File))
  let inv ← IO.ofExcept (Lean.Json.parse (← read 1) >>= Lean.fromJson? (α := ScopeRead.Inventory))
  let b ← IO.ofExcept (Lean.Json.parse (← read 2) >>= Lean.fromJson? (α := Bundle))
  let ids := b.checks.map Check.idx
  unless ScopeRead.validate f inv && b.calls.length == 88 && b.calls.map (live f) == b.flags &&
      ids.eraseDups.length == 8 && ids.all (fun i => b.flags[i]? == some false) &&
      b.checks.all (accept f b) do throw (IO.userError "invalid chain")
  let lost := b.edges.map fun e => b.checks.filterMap fun q =>
    if accept f { b with edges := b.edges.filter (fun x => (x.op != e.op && !(x.op == "page?+leafable" && ["page?", "leafable"].contains e.op)) || x.src != e.src) } q
    then none else some q.idx
  IO.println (b.flags.count true,b.flags.count true + ids.eraseDups.length,lost)
