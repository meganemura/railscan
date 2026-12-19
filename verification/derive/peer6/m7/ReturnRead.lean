import BoundCore
open BoundRead
namespace ReturnRead

def tags : String → Option (List String)
  | "::String" => some ["text","safe"]
  | "::String?" => some ["text","safe","nil"]
  | "::ActiveSupport::SafeBuffer" => some ["safe"]
  | "::ActiveSupport::SafeBuffer?" => some ["safe","nil"]
  | "bool" => some ["bool"]
  | _ => none

def parse (e : Whole.Entry) : Option (List String) := do
  let [sig] := e.branches | none
  let [args,"untyped }",ty] := sig.splitOn " -> " | none
  if args.startsWith "(" && args.endsWith ") ?{ (?)" then tags ty else none

def validRow (r : Row) : Bool :=
  r.proj.query.isNone || parse r.proj.candidate == some r.tags

def validate (f : BoundRead.File) := f.rows.all validRow && accept f

theorem inclusion (ok : validate f = true) (mem : e ∈ f.decoded)
    (newEntry : ∀ r ∈ f.rows, e ≠ r.proj.baseline) :
    ∃ r ∈ f.rows, ∃ q m, r.proj.query = some q ∧
      f.methods[q.methodId]? = some m ∧ e = r.proj.candidate ∧
      f.origins[q.methodId]? = some m.source ∧
      OriginRead.linkedHosts f.origins f.pool q ∧ parse e = some r.tags ∧
      ∀ v, Result m.rule v → v ∈ r.tags := by
  obtain ⟨all,accepted⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨r,hr,h⟩ := certified accepted mem
  rcases h with base|⟨q,m,hq,hm,eq,src,links,safe⟩
  · exact (newEntry r hr base).elim
  · refine ⟨r,hr,q,m,hq,hm,eq,src,links,?_,safe⟩
    have check := List.all_eq_true.mp all r hr
    simp [validRow,hq] at check
    exact eq.symm ▸ check

#print axioms inclusion
end ReturnRead

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let f ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := BoundRead.File))
  IO.println (Lean.toJson (ReturnRead.validate f)).compress
