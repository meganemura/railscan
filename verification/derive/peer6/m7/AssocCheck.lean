import Association
namespace AssocCheck
open Association
deriving instance DecidableEq for Ty

-- The decoder does not call the emitter. An independent RBS parser also
-- verifies the order and owner of all declarations.
def decode (f : Fact) (a : Action) (line : String) : Option Ty := do
  let [lhs,rhs] := line.splitOn " -> " | none
  let args := match a with | .put => "::" ++ f.target ++ "?" | _ => ""
  guard (lhs == s!"  def {methodName f.name a}: ({args})")
  if rhs == "bool" then some .boolean
  else if rhs == "bool?" then some .maybeBool
  else if rhs == "false" then some .negative
  else if rhs == "::" ++ f.target then some .record
  else if rhs == "::" ++ f.target ++ "?" then some .nullable
  else none

def pairs (f : Fact) (ls : List String) := (available f).zip ls

def accepted (f : Fact) (ls : List String) :=
  (emit f).isSome && (available f).length == ls.length &&
  (pairs f ls).all fun (a,line) => decode f a line == some (result a)

theorem every (ok : accepted f ls = true) (mem : (a,line) ∈ pairs f ls)
    (pre : accepts f.target .nullable old) (r : Run f.target old a v final) :
    ∃ ty, decode f a line = some ty ∧ accepts f.target ty v ∧
      accepts f.target .nullable final := by
  have checks := (Bool.and_eq_true _ _ |>.mp ok).2
  have hit := List.all_eq_true.mp checks _ mem
  exact ⟨result a,eq_of_beq hit,normal pre r⟩

theorem complete (ok : accepted f ls = true) (m : a ∈ available f) :
    ∃ line, (a,line) ∈ pairs f ls := by
  have len : (available f).length = ls.length := by
    simp [accepted] at ok
    exact ok.1.2
  have h : a ∈ (pairs f ls).map Prod.fst := by
    simp [pairs,List.map_fst_zip,len,m]
  obtain ⟨⟨x,l⟩,p,rfl⟩ := List.mem_map.mp h
  exact ⟨l,p⟩

#print axioms every
#print axioms complete
end AssocCheck

open AssocCheck Association
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc.json")) >>= Lean.fromJson? (α := List Fact))
  let mut rest := (← IO.FS.readFile (dir ++ "assoc.rbs")).splitOn "\n"
  let mut count := 0
  for f in fs do
    let head::tail := rest | throw (IO.userError "short")
    unless head == "class ::" ++ f.owner do throw (IO.userError "owner")
    let n := (available f).length
    let lines := tail.take n
    unless accepted f lines && tail[n]? == some "end" do throw (IO.userError f.name)
    for i in [:n] do
      let [left,right] := lines[i]!.splitOn " -> " | throw (IO.userError "shape")
      let changed := left ++ " -> " ++ (if right == "bool" then "bool?" else "bool")
      if accepted f (lines.set i changed) then throw (IO.userError "type")
      let bad := ((lines[i]!).splitOn " -> ").head! ++ " -> untyped"
      if accepted f (lines.set i bad) || accepted f (lines.eraseIdx i) then throw (IO.userError "accepted")
    count := count + n
    rest := tail.drop (n+1)
  unless rest == [""] do throw (IO.userError "extra")
  IO.println s!"{count} declarations, {count*3} rejected edits"
