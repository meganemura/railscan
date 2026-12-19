import AssocMany
namespace ManyGraph
open AssocMany
abbrev Columns := List (String × String)
abbrev Hop := String × String × String

inductive Route (cols : Columns) : String → List Hop → String → Prop
  | start : Route cols owner [] owner
  | step : (owner,fk) ∈ cols → (dest,pk) ∈ cols →
      Route cols dest rest final → Route cols owner ((dest,fk,pk)::rest) final

def resolve (cols : Columns) (owner : String) : List Hop → Option String
  | [] => some owner
  | (dest,fk,pk)::rest =>
    if cols.contains (owner,fk) && cols.contains (dest,pk) then resolve cols dest rest
    else none

theorem route : resolve cols owner path = some target ↔ Route cols owner path target := by
  induction path generalizing owner with
  | nil =>
    constructor
    · intro h; simp [resolve] at h; subst target; exact .start
    · intro h; cases h; rfl
  | cons h rest ih =>
    obtain ⟨dest,fk,pk⟩ := h
    constructor
    · simp [resolve,ih]
      exact fun a b r => .step a b r
    · intro h
      cases h with
      | step a b r => simp [resolve,a,b,ih,r]

structure Row extends Fact where
  chain : List Hop
  deriving Lean.FromJson

def eligible (cols : Columns) (r : Row) :=
  !r.chain.isEmpty && (emit ⟨true,true⟩ r.toFact).isSome &&
  cols.contains (r.target,"id") && resolve cols r.owner r.chain.reverse == some r.target

theorem typed (ok : eligible cols r = true) (on : enabled p m = true)
    (run : Run r.target p m v) :
    Route cols r.owner r.chain.reverse r.target ∧
    (r.target,"id") ∈ cols ∧ valid r.target m v := by
  simp [eligible,route] at ok
  exact ⟨ok.2,ok.1.2,(criterion _ _ _).mp on v run⟩

#print axioms route
#print axioms typed
end ManyGraph
open ManyGraph AssocMany
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cols ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many_columns.json")) >>= Lean.fromJson? (α := Columns))
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "many_graph.json")) >>= Lean.fromJson? (α := List Row))
  let mut raw := ""
  let mut checks := 0
  for r in rows do
    unless eligible cols r do throw (IO.userError r.name)
    let mut owner := r.owner
    for (dest,fk,pk) in r.chain.reverse do
      for cell in [(owner,fk),(dest,pk)] do
        if eligible (cols.filter (· != cell)) r then throw (IO.userError "missing column")
        checks := checks + 1
      owner := dest
    let [_,set,ids,setIds] := r.names | throw (IO.userError "members")
    raw := raw ++ s!"class ::{r.owner}\n"
    for (n,m) in [(set,Method.write),(ids,.ids),(setIds,.writeIds)] do
      raw := raw ++ s!"  def {n}: {sig r.target m}\n"
    raw := raw ++ "end\n"
  IO.FS.writeFile (dir ++ "many_graph.rbs") raw
  IO.println s!"{rows.length} routes, {checks} column withdrawals"
