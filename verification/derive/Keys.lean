import Pick
namespace Keys

structure Key where
  arg : String
  ret : String
  model : String
  op : String
  column : String
  table : String
  schemaTable : String
  schemaColumn : String
  sql : String
  formal : String
  forwarded : String
  deriving Lean.FromJson

def query (k : Key) (a : List String) : Lookup.Query := ⟨k.op,k.model,a⟩

def infer (k : Key) (a : List String) : Option (String × String) := do
  if !(k.table == k.schemaTable && k.column == k.schemaColumn && k.formal == k.forwarded && k.sql == "string" &&
    (k.op == "find_by" || k.op == "find_by!") &&
    ["dispatch","schema","stringEquality"].all a.contains) then none else
    let t ← Lookup.infer (query k a)
    pure ("::String",t)

theorem normal {k a input t v} (ok : infer k a = some (input,t))
    (call : Lookup.Call k.op v) (h : v ≠ .raised) :
    input = "::String" ∧
    ((v = .record ∧ (t = k.model ∨ t = k.model ++ "?")) ∨
     (v = .absent ∧ t = k.model ++ "?")) := by
  unfold infer at ok
  split at ok
  · contradiction
  cases he : Lookup.infer (query k a) <;> simp [he] at ok
  exact ⟨ok.1.symm, Lookup.result (he.trans (congrArg some ok.2)) call h⟩

structure Arm where
  available : List String
  actual : List (String × Option String)
  deriving Lean.FromJson

structure Bundle where
  prior : Pick.Chain
  keys : List Key
  arms : List Arm
  deriving Lean.FromJson

def additions (ks : List Key) (a : List String) :=
  ks.flatMap fun k => match infer k a with
    | none => []
    | some (arg,ret) => [(k.arg,arg),(k.ret,ret)]

def check (p : Pick.Chain) (ks : List Key) (arm : Arm) : Bool :=
  let ids := ks.flatMap fun k => [k.arg,k.ret]
  let extra := additions ks arm.available
  decide ids.Nodup && ids.all (fun id => p.actual.contains (id,none)) &&
    decide (p.actual.map (fun (id,t) => (id,t.or (extra.lookup id))) = arm.actual)

theorem preserves {p ks arm} (ok : check p ks arm = true) {id t}
    (old : (id,some t) ∈ p.actual) : (id,some t) ∈ arm.actual := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  rw [← ok.2]
  exact List.mem_map.mpr ⟨_,old,rfl⟩

#print axioms normal
#print axioms preserves
end Keys
open Lean
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "keys")
  let b ← IO.ofExcept (fromJson? (α := Keys.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  unless Pick.check b.prior do throw (IO.userError "bad prior")
  IO.println (toJson (b.arms.map (Keys.check b.prior b.keys))).compress
