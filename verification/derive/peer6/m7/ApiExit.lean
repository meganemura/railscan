import ScopedForward
open ScopedForward
namespace ApiExit

inductive Value where
  | blob (id : Nat)
  | user (id : Nat)
  | relation (id : Nat)
  | boolean (b : Bool)
  | null
  | other

inductive Body where
  | allocate | all | includes | predicate | lookup
  | tap (receiver : Body)
  | requireHit (query : Body)
  | branch (yes no : Body)
  deriving Lean.FromJson

inductive Returns : Body → Value → Prop
  | fresh : Returns .allocate (.blob i)
  | scope : Returns .all (.relation i)
  | eager : Returns .includes (.relation i)
  | flag : Returns .predicate (.boolean b)
  | hit : Returns .lookup (.user i)
  | miss : Returns .lookup .null
  | tap (ignored : Value) : Returns r v → Returns (.tap r) v
  | requireHit : Returns r v → v ≠ .null → Returns (.requireHit r) v
  | left : Returns a v → Returns (.branch a b) v
  | right : Returns b v → Returns (.branch a b) v

def infer : Body → Option String
  | .allocate => some "::ActiveStorage::Blob"
  | .all | .includes => some "::ActiveStorage::Blob::ActiveRecord_Relation"
  | .predicate => some "bool"
  | .lookup => some "::User?"
  | .tap r => infer r
  | .requireHit q => if infer q == some "::User?" then some "::User" else none
  | .branch a b => if infer a == infer b then infer a else none

def fits (ty : String) : Value → Prop
  | .blob _ => ty = "::ActiveStorage::Blob"
  | .relation _ => ty = "::ActiveStorage::Blob::ActiveRecord_Relation"
  | .boolean _ => ty = "bool"
  | .user _ => ty = "::User" ∨ ty = "::User?"
  | .null => ty = "::User?"
  | .other => False

theorem normal (run : Returns body v) (ok : infer body = some ty) : fits ty v := by
  induction run generalizing ty with
  | fresh | scope | eager | flag | miss => cases ok; rfl
  | hit => cases ok; exact Or.inr rfl
  | tap _ _ ih => exact ih ok
  | requireHit _ ne ih =>
    rw [infer] at ok
    split at ok
    · rename_i h
      cases ok
      have p := ih (beq_iff_eq.mp h)
      rename_i x r
      cases x <;> simp_all [fits]
    · contradiction
  | left _ ih =>
    rw [infer] at ok
    split at ok
    · exact ih ok
    · contradiction
  | right _ ih =>
    rw [infer] at ok
    split at ok
    · rename_i h
      exact ih ((beq_iff_eq.mp h).symm.trans ok)
    · contradiction

structure Row where
  body : Body
  cert : Cert
  deriving Lean.FromJson

def verify (r : Row) := check r.cert && infer r.body == some r.cert.expected

theorem propagated {S A : Type} {s t : S} {a : A} {v : Value} {enter leave : S → S → Prop}
    {call : Dispatch S A Value} (ok : verify row = true)
    (bridge : ∀ s a v t, call row.cert.target s a v t → Returns row.body v)
    (run : Normal call enter leave row.cert.resolved s a v t) :
    fits row.cert.decoded v := by
  simp only [verify,Bool.and_eq_true,beq_iff_eq] at ok
  exact sound call (fun _ _ _ => True) (fun ty _ x => fits ty x)
    ok.1 (fun _ _ _ _ _ _ h => normal (bridge _ _ _ _ h) ok.2)
    (fun _ _ _ _ h => h) (fun _ _ _ _ h => h) trivial run

example : Returns (.tap .allocate) (.blob 1) := .tap .null .fresh
#print axioms normal
#print axioms propagated
end ApiExit

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ApiExit.Row))
  IO.println (Lean.toJson (cases.map ApiExit.verify)).compress
