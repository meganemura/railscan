import Lean.Data.Json
namespace FetchConstant
structure Row where
  key : String
  parent : String
  available : List String
  query : String
  keys : List String
  parentType : String
  deriving Lean.FromJson

def check (r : Row) (d : String × String) :=
  r.available == [r.parent] && r.query ∈ r.keys &&
  r.parentType == "::Hash[::Symbol, ::String]" &&
  r.key == d.1 && d.2 == "::String"

-- Only one-argument Hash#fetch without a block. A miss raises.
inductive Exit (α : Type) where
  | normal (x : α)
  | missing

def fetch (table : String → Option α) (k : String) : Exit α :=
  match table k with
  | none => .missing
  | some x => .normal x

theorem checked {α : Type} {x : α} (typed : String → α → Prop)
    (table : String → Option α) (ok : check r d = true)
    (parent : r.parent ∈ r.available → r.parentType = "::Hash[::Symbol, ::String]" →
      ∀ k v, table k = some v → typed "::String" v)
    (ret : fetch table r.query = .normal x) :
    r.key = d.1 ∧ typed d.2 x := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  refine ⟨ok.1.2, ?_⟩
  rw [ok.2]
  apply parent (by rw [ok.1.1.1.1]; simp) ok.1.1.2 r.query
  unfold fetch at ret
  split at ret
  · contradiction
  · cases ret; assumption

theorem revoked {r : Row} (h : r.available = []) : check r d = false := by simp [check,h]
#print axioms checked
#print axioms revoked
end FetchConstant
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson?
    (α := List (FetchConstant.Row × (String × String))))
  IO.println (Lean.toJson (cases.map fun (r,d) => FetchConstant.check r d)).compress
