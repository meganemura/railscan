import Lean
namespace RedirectUnion

structure Contract where
  status : List String
  render : List String
  scope : List String
  deriving Lean.FromJson

inductive Exit (c : Contract) : Nat → String → Prop where
  | status : v ∈ c.status → Exit c 507 v
  | verified : Exit c 507 v → Exit c 509 v
  | unverified : v ∈ c.render → Exit c 509 v
  | invalid : Exit c 509 v → Exit c 516 v
  | rescue : Exit c 509 v → Exit c 516 v
  | assigned : v ∈ c.scope → Exit c 516 v
  | skipped : Exit c 516 "nil"

def derive (c : Contract) (i : Nat) :=
  match i with
  | 507 => c.status
  | 509 => c.status ++ c.render
  | 516 => c.status ++ c.render ++ c.scope ++ ["nil"]
  | _ => []

theorem sound (h : Exit c i v) : v ∈ derive c i := by
  induction h <;> simp_all [derive] <;> grind

def check (c : Contract) (rows : List (List String)) :=
  [507,509,516].zipWith (fun i allowed => (derive c i).all allowed.contains) rows

theorem included {allowed : List String} (h : Exit c i v)
    (ok : (derive c i).all allowed.contains = true) : v ∈ (allowed : List String) :=
  List.contains_iff_mem.mp ((List.all_eq_true.mp ok) _ (sound h))

#print axioms included
end RedirectUnion
open RedirectUnion
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let xs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (Contract × List (List String))))
  IO.println (Lean.toJson (xs.map fun (c,rows) => check c rows)).compress
