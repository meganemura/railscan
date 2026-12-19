import HelperLookupCore
import ViewYieldCore
import BlockCallerCore
namespace HelperBind
structure Packet where
  lookup : HelperLookup.Row
  yieldSite : ViewYield.Evidence
  caller : BlockCaller.Case
  owner : String
  name : String
  methodName : String
  deriving Lean.FromJson

def check (p : Packet) :=
  HelperLookup.check p.lookup && ViewYield.check p.yieldSite &&
  BlockCaller.accepts p.caller && p.lookup.expected == p.owner &&
  p.name == p.methodName && p.yieldSite.arguments == p.caller.args &&
  p.yieldSite.lhs.startsWith ("def " ++ p.name ++ ": ")

theorem chain {p : Packet} {xs ys actual}
    (ok : check p = true) (context : xs ∈ p.lookup.contexts)
    (real : HelperLookup.Realizes xs ys)
    (edge : HelperLookup.first ys = some p.owner →
      p.name = p.methodName → ViewYield.Emit p.yieldSite.path actual) :
    HelperLookup.first ys = some p.owner ∧
    p.yieldSite.newLine = ViewYield.render p.yieldSite actual ∧
    BlockCaller.bind p.caller.params actual = some p.caller.locals := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨lookup,site⟩,bind⟩,owner⟩,name⟩,args⟩,_⟩ := ok
  have dispatch := HelperLookup.every lookup context real
  rw [owner] at dispatch
  have emitted := edge dispatch name
  refine ⟨dispatch,(ViewYield.delivered site emitted).1,?_⟩
  simp only [ViewYield.check,Bool.and_eq_true,beq_iff_eq] at site
  rw [ViewYield.exactArgs site.1.1 emitted,args]
  exact BlockCaller.linked _ bind
#print axioms chain
end HelperBind
open Lean HelperBind
def main (args : List String) : IO Unit := do
  let .ok ps := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Packet)
    | throw (IO.userError "invalid packet")
  IO.println (toJson (ps.map check)).compress
