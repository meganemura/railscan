import Columns
open Columns
namespace ColumnCallers

structure Caller where
  key : List String
  host : String
  targets : List String
  guard : Bool
  safe : Bool
  ret : String
  deriving Lean.FromJson

def inventory (c : Caller) :=
  (c.key == ["::ApiToken","false","record_use"] && c.host == "::ApiToken" &&
   c.targets == [c.host] && c.guard && !c.safe) ||
  (c.key == ["::Oauth::AccessToken","false","record_use"] &&
   c.host == "::Oauth::AccessToken" && c.targets == [c.host,"::Oauth::RefreshToken"] &&
   c.guard && c.safe) ||
  (c.key == ["::Oauth::DeviceGrant::Redemption","false","record_poll"] &&
   c.host == "::Oauth::DeviceGrant" && c.targets == [c.host] && !c.guard && !c.safe)

def eligible (d : Bundle) (h : String) (r : Row) :=
  checked d.links r && r.name == one && r.hosts.contains h &&
    d.links.any fun l => l.host == h && l.name == one && l.provider == r.owner

def accept (d : Bundle) (c : Caller) :=
  inventory c && c.targets.head? == some c.host && c.targets.all (fun h => d.rows.any (eligible d h)) &&
    c.ret == (if c.guard || c.safe then "bool?" else "bool")

-- A prefix may have effects before the tail. Only the final call
-- determines the value. Missing receiver or false guard bypasses it.
inductive Exit (run : Run A S V) (c : Caller) (null : V) : S → S → V → Prop where
  | skip : (c.guard || c.safe) = true → Exit run c null s t null
  | tail : c.targets.getLast? = some h → run h one a mid t v → Exit run c null s t v

theorem normalExit {run : Run A S V} {compareOne : S → V → Prop} {boolean : V → Prop}
    (ok : accept d c = true)
    (forward : ∀ h, bound d.links h one = true → ∀ a s t v, run h one a s t v →
      ∃ args mid, run h many args mid t v)
    (finish : ∀ h, bound d.links h many = true → ∀ a s t v, run h many a s t v → compareOne t v)
    (ordinary : ∀ t v, compareOne t v → boolean v)
    (exit : Exit run c null s t v) :
    (c.ret = "bool" ∧ boolean v) ∨ (c.ret = "bool?" ∧ (v = null ∨ boolean v)) := by
  simp only [accept,Bool.and_eq_true,beq_iff_eq] at ok
  cases exit with
  | skip cond => exact .inr ⟨by simpa [cond] using ok.2,.inl rfl⟩
  | tail last call =>
    rename_i h a mid
    have mem : h ∈ c.targets := (List.singleton_suffix_iff_getLast?_eq_some.mpr last).subset (by simp)
    obtain ⟨r,_,e⟩ := List.any_eq_true.mp (List.all_eq_true.mp ok.1.2 h mem)
    simp only [eligible,Bool.and_eq_true,beq_iff_eq,List.contains_iff_mem] at e
    rw [← e.1.1.2] at call
    have valid := (Columns.normal e.1.1.1 e.1.2 (forward h) (finish h) ordinary call).2
    split at ok
    · exact .inr ⟨ok.2,.inr valid⟩
    · exact .inl ⟨ok.2,valid⟩

#print axioms normalExit
end ColumnCallers
open ColumnCallers

def main (args : List String) : IO Unit := do
  let d ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := Bundle))
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args[1]!) >>= Lean.fromJson? (α := List Caller))
  unless cs.length == 3 && (cs.map Caller.key).eraseDups.length == 3 && cs.all (accept d) do throw (IO.userError "caller")
  let mut cuts := 0
  for c in cs do
    if accept d {c with ret := if c.ret == "bool" then "bool?" else "bool"} then
      throw (IO.userError "different projection")
    if accept d {c with targets := c.targets.tail} || accept d {c with safe := !c.safe} then
      throw (IO.userError "changed call path")
    for l in d.links do
      let ls := d.links.filter fun x => x.name != l.name || x.host != l.host
      let lost := !accept {d with links := ls} c
      if lost != c.targets.contains l.host then throw (IO.userError "wrong dependency")
      if lost then cuts := cuts + 1
  IO.println (cs.length,cuts)
