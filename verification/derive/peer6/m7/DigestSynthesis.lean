import DigestCall
namespace DigestSynthesis
open Body DigestCall

def infer (tree : Expr) : Option String :=
  if accepts tree then some "::String" else none

def denotes (rbs : String) (v : V) := rbs = "::String" ∧ ∃ s, v = .str s

theorem normal {tree ty w n s v post}
    (issued : infer tree = some ty)
    (api : ∀ recv text heap y h, World.send w site recv [.str text] heap = some (.ok y,h) →
      ∃ z, y = .str z)
    (ok : Allows w n tree s (.normal v) post) : denotes ty v := by
  unfold infer at issued
  split at issued
  next accepted =>
    cases issued
    exact ⟨rfl,checked accepted api ok⟩
  contradiction
#print axioms normal
end DigestSynthesis

def synthesize : IO Unit := do
  let raw ← IO.FS.readFile "trees.json"
  let trees ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Body.Expr))
  IO.println (Lean.toJson (trees.map DigestSynthesis.infer)).compress
#eval synthesize
