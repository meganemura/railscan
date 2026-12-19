import RawViewsCore
open BoundRead

def failures (f : File) :=
  f.rows.zipIdx.filterMap fun (r,i) =>
    if decide (some (choose f r) = f.decoded[i]?) then none else some i

def main (args : List String) : IO Unit := do
  let (f,_,_,_) ← RawViews.load args
  let some orig := f.origins[28]? | throw (IO.userError "origin")
  let some ev := f.pool[538]? | throw (IO.userError "host")
  unless orig.name == "highlight_searched_content" && ev.entry.row.host == 15 &&
      ev.source == some orig do throw (IO.userError "source")
  let stale := {orig with digest := "changed"}
  let changed := {f with pool := f.pool.set! 538 {ev with source := some stale}}
  let moved := {f with origins := f.origins.set! 28 stale}
  let both := {moved with pool := moved.pool.map fun e =>
    if e.entry.methodId == 28 then {e with source := some stale} else e}
  let tests := [changed,moved,both]
  for x in tests do
    if accept x then throw (IO.userError "stale source passed")
    IO.println (failures x)
  let allChanged := {both with methods := both.methods.map fun m =>
    if m.source == orig then {m with source := stale} else m}
  unless accept allChanged do throw (IO.userError "expected common drift")
  unless (tests.map failures).map List.length == [13,14,14] do throw (IO.userError "scope")
  IO.println "synchronized drift requires a separate source pin"
