import ConcernWrite
open ConcernWrite ConcernHosts
namespace WriterCut
structure Facts where
  host : Host
  bound : Bool
  generated : Bool
  guard : Bool

def propose (e : Facts) :=
  if e.bound && e.generated && (e.host.field != "token" || e.guard)
  then declaration e.host else none

theorem required (ok : propose e = some row) :
    e.bound = true ∧ e.generated = true ∧
    (e.host.field = "token" → e.guard = true) ∧ declaration e.host = some row := by
  unfold propose at ok
  split at ok <;> simp_all <;> grind

#print axioms required
end WriterCut

open WriterCut
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let hs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "hosts.json")) >>= Lean.fromJson? (α := List Host))
  for (lost,i) in hs.zipIdx do
    let rows := hs.filterMap fun h => propose ⟨h,h != lost,true,true⟩
    IO.FS.writeFile (dir ++ s!"writeLoss{i}.rbs") (String.join rows)
  for (key,gen,guard) in [("api",false,true),("guard",true,false)] do
    let rows := hs.filterMap fun h => propose ⟨h,true,gen,guard⟩
    IO.FS.writeFile (dir ++ key ++ "Loss.rbs") (String.join rows)
