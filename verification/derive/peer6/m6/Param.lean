import ParamCore
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse raw >>= Lean.fromJson? (α := List Param.Certificate)
    | throw (IO.userError "bad input")
  unless rows.length == 10 && rows.all Param.accepts do
    throw (IO.userError "mismatch")
  IO.println "ten model inclusions"
  for row in rows do
    if Param.accepts {row with signature := "() -> ::String"} ||
       Param.accepts {row with key := row.key ++ "!"} ||
       Param.accepts {row with ir := .node "nil" "" []} then
      throw (IO.userError "unsafe mutation")
  IO.println "30 mutations rejected"
