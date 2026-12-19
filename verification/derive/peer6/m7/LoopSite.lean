import LoopFamily
namespace LoopSite
open LoopFamily LoopRelease

structure Call where
  index : Nat
  text : String
  receiver : String
  name : String
  literalInput : Bool
  resolved : Bool
  deriving Lean.FromJson

def eligible (cs : List Claim) (site : Call) (r : Row) :=
  site.literalInput && site.resolved && site.receiver == r.receiver &&
  site.name == r.name && admitFamily site.resolved [r] cs

def project (cs : List Claim) (rows : List Row) (site : Call) :=
  match rows.filter (fun r => site.receiver == r.receiver && site.name == r.name) with
  | [r] => if eligible cs site r then some r else none
  | _ => none

theorem localResult (ok : project cs rows site = some r) :
    r ∈ rows ∧ site.resolved = true ∧ site.literalInput = true ∧
    site.receiver = r.receiver ∧ site.name = r.name ∧
    ∃ c ∈ cs, c.expected.receiver = r.receiver ∧
    c.expected.name = r.name ∧ c.observed = some c.expected ∧
    ∃ ty, release c = some ty ∧ r.signature = "(::String) -> " ++ ty ∧
    ∀ xs v, LoopCleanup.execute c.site xs = some v → LoopLookup.denotes ty v := by
  unfold project at ok
  split at ok
  · rename_i u h
    split at ok
    · rename_i a
      cases ok
      have m : r ∈ rows.filter (fun x => site.receiver == x.receiver && site.name == x.name) := by rw [h]; simp
      have mem := (List.mem_filter.mp m).1
      simp only [eligible,Bool.and_eq_true_iff,beq_iff_eq] at a
      exact ⟨mem,a.1.1.1.2,a.1.1.1.1,a.1.1.2,a.1.2,(every (r := r) a.2 (by simp)).2⟩
    · contradiction
  · contradiction
#print axioms localResult
end LoopSite

open LoopSite LoopFamily LoopRelease
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "claims.json")) >>= Lean.fromJson? (α := List Claim))
  let sites ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "sites.json")) >>= Lean.fromJson? (α := List Call))
  unless sites.length == 25 && sites.map Call.index == List.range 25 do throw (IO.userError "inventory")
  for kind in ["extend","singleton"] do
    let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ kind ++ ".json")) >>= Lean.fromJson? (α := List Row))
    let mut output := ""
    for site in sites do
      if let some r := project cs rows site then
        for alt in [{site with resolved := false},{site with literalInput := false}] do
          if (project cs rows alt).isSome then throw (IO.userError "missing premise")
        if (project cs (r :: rows) site).isSome then throw (IO.userError "ambiguous")
        output := output ++ s!"{site.index}\t{r.receiver}\t{r.name}\t{r.signature}\n"
    IO.FS.writeFile (dir ++ kind ++ ".tsv") output
