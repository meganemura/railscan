import Lean
namespace ReaderOwner
structure Site where
  owner : String
  name : String
  arity : Int
  path : Option String
  line : Option Nat
  sha : Option String
  deriving Lean.FromJson, DecidableEq
structure Row where
  expected : Site
  actual : Option Site
  deriving Lean.FromJson

def observed (r : Row) :=
  r.expected.path.isSome && r.expected.line.isSome && r.expected.sha.isSome &&
  decide (r.actual = some r.expected)

theorem matchesSite (ok : observed r = true) :
    r.actual = some r.expected ∧ r.expected.path ≠ none ∧
      r.expected.line ≠ none ∧ r.expected.sha ≠ none := by
  simp [observed] at ok
  refine ⟨ok.2, ?_, ?_, ?_⟩ <;> intro h <;> simp [h] at ok

def gate (rs : List Row) (required : List (String × String)) :=
  required.all fun key =>
    rs.any fun r => (r.expected.owner,r.expected.name) == key && observed r

theorem depends (ok : gate rs required = true) (m : key ∈ required) :
    ∃ r ∈ rs, (r.expected.owner,r.expected.name) = key ∧ r.actual = some r.expected := by
  obtain ⟨r,h,eq⟩ := List.any_eq_true.mp (List.all_eq_true.mp ok key m)
  obtain ⟨k,g⟩ := Bool.and_eq_true_iff.mp eq
  exact ⟨r,h,eq_of_beq k,(matchesSite g).1⟩
#print axioms depends
end ReaderOwner
open ReaderOwner
def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Row))
  let keys := rows.map fun r => (r.expected.owner,r.expected.name)
  let search := keys.filter (·.1 == "::Search")
  unless rows.length == 57 && decide keys.Nodup && (rows.filter observed).length == 20 &&
      search.length == 12 && gate rows search && !gate rows keys do throw (IO.userError "coverage")
  for r in rows.filter observed do
    let e := r.expected
    for alt in [{e with arity := e.arity+1},{e with line := none},{e with owner := "::Other"},
      {e with sha := none},{e with name := e.name ++ "="},{e with path := none}] do
      if observed ⟨e,some alt⟩ then throw (IO.userError "substitution")
    if e.owner == "::Search" then
      let rest := rows.filter fun x => x.expected.name != e.name || x.expected.owner != e.owner
      if gate rest search then throw (IO.userError "incomplete")
