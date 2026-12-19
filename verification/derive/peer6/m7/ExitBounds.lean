import Lean.Data.Json
namespace ExitBounds

structure Case where
  bounds : List (List String)
  allowed : List String
  deriving Lean.FromJson

def valid (c : Case) :=
  !c.bounds.isEmpty && c.bounds.all fun xs =>
    !xs.isEmpty && xs.all (fun x => c.allowed.contains x)

theorem normal (ok : valid c = true)
    (complete : xs ∈ c.bounds) (api : result ∈ xs) : result ∈ c.allowed := by
  have all := (Bool.and_eq_true_iff.mp ok).2
  have row := (Bool.and_eq_true_iff.mp (List.all_eq_true.mp all xs complete)).2
  exact List.contains_iff_mem.mp (List.all_eq_true.mp row result api)
#print axioms normal
end ExitBounds

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List ExitBounds.Case))
  IO.println (Lean.toJson (cases.map ExitBounds.valid)).compress
