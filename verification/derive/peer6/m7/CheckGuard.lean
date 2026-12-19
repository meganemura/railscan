import GuardSite
open Body
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let pairs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List (Translation.Source × Expr)))
  IO.println (Lean.toJson (pairs.map fun (src,ir) => GuardSite.check src ir)).compress
