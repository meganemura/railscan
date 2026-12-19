import PeerWrites
open Body

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Writes.Row))
  let accepted := rows.filter fun r => (Writes.parse r.expr).map Writes.typeOf == some r.ty
  for r in accepted do
    if (Writes.parse r.expr).map Writes.typeOf == some "untyped" then
      throw (IO.userError "wrong type accepted")
  IO.println (accepted.map (·.line))
