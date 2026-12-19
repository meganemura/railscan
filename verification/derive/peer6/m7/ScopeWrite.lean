import Lean
namespace ScopeWrite
structure Entry where
  owner : String
  name : String
  through : Bool
  nested : Bool
  singular : Bool
  deriving Lean.FromJson

def permitted (e : Entry) := !e.through || (!e.nested && e.singular)

-- Only the structural check on actual association changes, not
-- authorization, normalization, transaction success or callbacks.
inductive Step (e : Entry) : Bool → Prop
  | noop : Step e false
  | direct : e.through = false → Step e true
  | join : e.nested = false → e.singular = true → Step e true

theorem changes : Step e true ↔ permitted e = true := by
  simp [permitted]
  constructor
  · intro h
    cases h with
    | direct p => exact .inl p
    | join a b => exact .inr ⟨a,b⟩
  · rintro (p | ⟨a,b⟩)
    · exact .direct p
    · exact .join a b

theorem unchangedOnly (stop : permitted e = false) (r : Step e changed) :
    changed = false := by
  cases changed with
  | false => rfl
  | true => exact (changes.mp r).symm.trans stop

#print axioms changes
#print axioms unchangedOnly
end ScopeWrite
open ScopeWrite
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "scope_paths.json")) >>= Lean.fromJson? (α := List Entry))
  IO.FS.writeFile (dir ++ "scope_gate.json") (Lean.toJson (fs.map permitted)).compress
