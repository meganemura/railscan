import Lean.Data.Json
namespace Complete
structure Row where
  before : List (Option String)
  added : List (Option String)
  after : List String
deriving Lean.FromJson

def fills : List (Option String) → List (Option String) → List String → Bool
| [], [], [] => true
| some x :: xs, none :: ys, z :: zs
| none :: xs, some x :: ys, z :: zs => x == z && fills xs ys zs
| _, _, _ => false

theorem origin {xs ys zs} (ok : fills xs ys zs = true) (i : Nat) (t : String) :
    zs[i]? = some t ↔
    (xs[i]? = some (some t) ∧ ys[i]? = some none) ∨
    (xs[i]? = some none ∧ ys[i]? = some (some t)) := by
  induction xs generalizing ys zs i with
  | nil => cases ys <;> cases zs <;> simp_all [fills]
  | cons x xs ih =>
    cases ys with
    | nil => cases x <;> simp [fills] at ok
    | cons y ys =>
      cases x <;> cases y <;> cases zs <;> simp [fills] at ok
      all_goals
        obtain ⟨rfl,h⟩ := ok
        cases i with
        | zero => simp
        | succ i => simpa using ih h i
end Complete
#print axioms Complete.origin
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse data >>= Lean.fromJson? (α := List Complete.Row)
    | throw (IO.userError "bad input")
  unless !rows.isEmpty && rows.all (fun r => Complete.fills r.before r.added r.after) do
    throw (IO.userError "overlap or gap")
