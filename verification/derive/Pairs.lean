import Keys
namespace Pairs

-- Model the observable value for one key after Hash construction.
def lastAt {K V : Type} [DecidableEq K] (k : K) (rows : List (K × V)) :=
  (rows.reverse.find? (fun p => decide (p.1 = k))).map Prod.snd

theorem bound {K V : Type} [DecidableEq K] {k : K} {v : V}
    {rows : List (K × V)} {P : K → V → Prop}
    (typed : ∀ p ∈ rows, P p.1 p.2) (hit : lastAt k rows = some v) : P k v := by
  obtain ⟨⟨key,value⟩,found,eq⟩ := Option.map_eq_some_iff.mp hit
  have h := List.find?_some found
  simp at h eq
  subst k v
  exact typed _ (List.mem_reverse.mp (List.mem_of_find?_eq_some found))

example : lastAt "k" [("k",1),("k",2)] = some 2 := by decide

structure Column where
  requested : String
  name : String
  table : String
  sql : String
  nonnull : Bool
  deriving Lean.FromJson

def decode (table : String) (c : Column) : Option String := do
  guard (c.requested == c.name && table == c.table)
  let t ← match c.sql with
    | "string" => some "::String"
    | "float" => some "::Float"
    | "bigint" | "integer" => some "::Integer"
    | _ => none
  pure (if c.nonnull then t else t ++ "?")

structure Plan where
  slot : String
  table : String
  left : Column
  right : Column
  deriving Lean.FromJson

def infer (p : Plan) (a : List String) : Option String := do
  guard (["schema","pluck","to_h","dispatch"].all a.contains)
  let l ← decode p.table p.left
  let r ← decode p.table p.right
  pure ("::Hash[" ++ l ++ ", " ++ r ++ "]")

structure Batch where
  prior : Keys.Arm
  plans : List Plan
  arms : List Keys.Arm
  withdrawn : Keys.Arm
  deriving Lean.FromJson

def check (b : Batch) (arm : Keys.Arm) : Bool :=
  let ids := b.plans.map Plan.slot
  let entries := b.plans.map fun p => (p.slot,infer p arm.available)
  decide ids.Nodup && ids.all (fun id => b.prior.actual.contains (id,none)) &&
    decide (b.prior.actual.map (fun (id,t) => (id,t.or (entries.lookup id).join)) = arm.actual)

-- Recompute from the pre-projection layer. No new projection can survive.
def noSchema (k : Keys.Bundle) (b : Batch) : Bool :=
  let disabled := { k.prior with dependencies := k.prior.dependencies.filter (· != "schema") }
  let p := { disabled with actual := disabled.base.actual }
  Pick.check p && !b.withdrawn.available.contains "schema" &&
    Keys.check p k.keys b.withdrawn &&
    check { b with prior := b.withdrawn } b.withdrawn &&
    decide (b.withdrawn.actual = p.base.actual)

theorem rollback {k b} (ok : noSchema k b = true) :
    b.withdrawn.actual = k.prior.base.actual := by
  exact of_decide_eq_true (Bool.and_eq_true_iff.mp ok).2

#print axioms rollback
#print axioms bound
end Pairs
open Lean
def main (args : List String) : IO Unit := do
  let [file,keys] := args | throw (IO.userError "pairs keys")
  let b ← IO.ofExcept (fromJson? (α := Pairs.Batch) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  let k ← IO.ofExcept (fromJson? (α := Keys.Bundle) (← IO.ofExcept (Json.parse (← IO.FS.readFile keys))))
  unless b.prior.available == ["dispatch","schema","stringEquality","find_by","find_by!"] do
    throw (IO.userError "not baseline")
  unless Pick.check k.prior && Keys.check k.prior k.keys b.prior do throw (IO.userError "bad prior")
  IO.println (toJson (b.arms.map (Pairs.check b) ++ [Pairs.noSchema k b,Pairs.noSchema k { b with withdrawn := { b.withdrawn with actual := b.prior.actual } }])).compress
