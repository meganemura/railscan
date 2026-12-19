import LoopRelease
namespace LoopFamily
open LoopRelease

structure Row where
  receiver : String
  origin : String
  name : String
  signature : String
  deriving Lean.FromJson, DecidableEq

def applies (cs : List Claim) (c : Claim) (r : Row) :=
  c.expected.receiver == r.receiver && c.expected.name == r.name &&
  (c.expected.owner == r.origin || cs.any fun root =>
    root.expected.receiver == r.origin && root.expected.owner == c.expected.owner &&
    root.expected.name == r.name && root.site.guard == c.site.guard &&
    root.site.raises == c.site.raises && valid root) &&
  match release c with
  | none => false
  | some ty => r.signature == "(::String) -> " ++ ty

def admitFamily (closed : Bool) (rs : List Row) (cs : List Claim) :=
  closed && !rs.isEmpty && rs.all (fun r => cs.any (fun c => applies cs c r))

theorem every (ok : admitFamily closed rs cs = true) (m : r ∈ rs) :
    closed = true ∧ ∃ c ∈ cs, c.expected.receiver = r.receiver ∧
    c.expected.name = r.name ∧ c.observed = some c.expected ∧
    ∃ ty, release c = some ty ∧ r.signature = "(::String) -> " ++ ty ∧
    ∀ xs v, LoopCleanup.execute c.site xs = some v → LoopLookup.denotes ty v := by
  obtain ⟨a,all⟩ := Bool.and_eq_true_iff.mp ok
  have cl := (Bool.and_eq_true_iff.mp a).1
  obtain ⟨c,mc,h⟩ := List.any_eq_true.mp (List.all_eq_true.mp all r m)
  unfold applies at h
  cases eq : release c with
  | none => simp [eq] at h
  | some ty =>
    simp [eq] at h
    exact ⟨cl,c,mc,h.1.1.1,h.1.1.2,(exactBinding eq).1,ty,eq,h.2,fun _ _ run => (result eq run).2⟩
#print axioms every
end LoopFamily

open LoopRelease LoopFamily

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "claims.json")) >>= Lean.fromJson? (α := List Claim))
  unless cs.length == 5 do throw (IO.userError "claims")
  for kind in ["extend","singleton"] do
    let rs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ kind ++ ".json")) >>= Lean.fromJson? (α := List Row))
    unless rs.length == 15 && decide (rs.map Row.receiver).Nodup do throw (IO.userError "inventory")
    for c in cs do
      let family := rs.filter (fun r => r.name == c.site.name)
      let root := family.filter (fun r => r.receiver == c.expected.receiver)
      unless family.length == 3 && root.length == 1 && admitFamily true root cs &&
          !admitFamily false root cs && !admitFamily true family cs do throw (IO.userError "scope")
      -- Positive control only. Descendant evidence here is synthetic.
      let copies := family.map fun r =>
        let b := {c.expected with receiver := r.receiver}
        {c with expected := b, observed := some b}
      unless admitFamily true family copies do throw (IO.userError "complete")
      for child in family do
        let withdrawn := copies.map fun a =>
          if a.expected.receiver == child.receiver then {a with observed := none} else a
        if admitFamily true family withdrawn then throw (IO.userError "missing receiver")
    IO.println (kind,rs.length)
