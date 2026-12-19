import RawViewsCore
namespace ViewInventory
abbrev Lookup := Std.HashMap String String
abbrev Rows := List (String × String)

def same (raw : Lookup) (rows : Rows) :=
  raw.size == rows.length && (rows.map Prod.fst).eraseDups.length == rows.length &&
    rows.all (fun kv => raw[kv.1]? == some kv.2)

theorem exact (ok : same raw rows = true) (mem : (key,sig) ∈ rows) :
    raw[key]? = some sig := by
  exact beq_iff_eq.mp (List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 _ mem)

theorem unique (ok : same raw rows = true)
    (a : (key,left) ∈ rows) (b : (key,right) ∈ rows) : left = right :=
  Option.some.inj ((exact ok a).symm.trans (exact ok b))

#print axioms exact
#print axioms unique
end ViewInventory
open ViewInventory

def main (args : List String) : IO Unit := do
  let (_,_,_,raw) ← RawViews.load args
  let text ← IO.FS.readFile (args[3]! ++ ".named")
  let rows ← IO.ofExcept (Lean.Json.parse text >>= Lean.fromJson? (α := Rows))
  unless same raw rows do throw (IO.userError "mismatch")
  let first :: second :: rest := rows | throw (IO.userError "empty inventory")
  if same raw (first::rest) || same raw (second::second::rest) ||
      same raw ((first.1,first.2 ++ "?")::second::rest) then throw (IO.userError "stale")
  IO.println rows.length
