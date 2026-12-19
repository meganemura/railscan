import Recovery
import Lean.Data.Json
open Recovery

structure Query where
  left : Name
  right : Name
  target : Name
  deriving Lean.FromJson

instance (l r t : Name) : Decidable (possible l r t) := by
  unfold possible
  infer_instance

def main (args : List String) : IO Unit := do
  let json ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!))
  let rows : List Query ← IO.ofExcept (Lean.fromJson? json)
  let answers := rows.map fun r => decide (possible r.left r.right r.target)
  IO.println (Lean.toJson answers).compress

example : "slice!".toUTF8.data.toList.map UInt8.toNat ∉
    Recovery.bounded [] [33] (["reverse","tidy_bytes"].map
      (fun s => s.toUTF8.data.toList.map UInt8.toNat)) := by decide
