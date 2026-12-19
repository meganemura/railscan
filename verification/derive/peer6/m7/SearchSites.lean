import ExtendedCuts
import ReaderOwner
namespace SearchSites
open Bundle ReaderOwner ExtendedCuts OwnerEffects
structure Evidence where
  member : Member
  site : Row
  hidden : Bool
  deriving Lean.FromJson

def matchesRow (e : Evidence) :=
  (e.member.owner == e.site.expected.owner) &&
  (e.member.name == e.site.expected.name) &&
  (e.hidden == (e.member.name == "initialize")) &&
  observed e.site

def audit (es : List Evidence) (orig : List Member) :=
  decide (es.map Evidence.member = orig.filter (·.owner == "::Search")) &&
  es.all matchesRow

theorem witnessed {m : Member} (ok : audit es orig = true)
    (mem : m ∈ orig) (owner : m.owner = "::Search") :
    ∃ e ∈ es, e.member = m ∧ e.site.actual = some e.site.expected ∧
      e.site.expected.owner = m.owner ∧ e.site.expected.name = m.name ∧
      e.hidden = (m.name == "initialize") := by
  obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp ok
  have h : m ∈ es.map Evidence.member := by
    rw [of_decide_eq_true eq]
    simp [mem,owner]
  obtain ⟨e,me,rfl⟩ := List.mem_map.mp h
  have g := List.all_eq_true.mp all e me
  simp only [matchesRow,Bool.and_eq_true_iff,beq_iff_eq] at g
  exact ⟨e,me,rfl,(matchesSite g.2).1,g.1.1.1.symm,g.1.1.2.symm,g.1.2⟩

theorem surviving {m : Member} {s : Scenario} (ok : audit es orig = true)
    (v : respects s.nodes links s.taint = true)
    (c : ClosureFilter.accepted s.nodes orig s.actual = true)
    (mem : m ∈ s.actual) (owner : m.owner = "::Search") :
    (∃ e ∈ es, e.member = m ∧ e.site.actual = some e.site.expected ∧
      e.site.expected.owner = m.owner ∧ e.site.expected.name = m.name ∧
      e.hidden = (m.name == "initialize")) ∧
    ∀ d, Reaches links m.name d → d ∉ s.taint :=
  ⟨witnessed ok ((ClosureFilter.exactRows c m).mp mem).1 owner,
    fun _ path => outputSafe v c mem owner path⟩
#print axioms surviving
end SearchSites

open SearchSites OwnerEffects
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let suite ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_effects.json")) >>= Lean.fromJson? (α := Suite))
  let orig ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "extended_members.json")) >>= Lean.fromJson? (α := Input))
  let es ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "search_sites.json")) >>= Lean.fromJson? (α := List Evidence))
  unless es.length == 23 && audit es orig.output && suite.cases.length == 35 do throw (IO.userError "sites")
  for e in es do
    for alt in [{e with hidden := !e.hidden}, {e with site := {e.site with actual := none}},
        {e with member := {e.member with signatures := []}}] do
      if audit (es.map fun x => if x.member = e.member then alt else x) orig.output then
        throw (IO.userError "substitution")
  let links := suite.calls ++ suite.reads ++ suite.writes
  for s in suite.cases do
    unless respects s.nodes links s.taint && ClosureFilter.accepted s.nodes orig.output s.actual do
      throw (IO.userError s.name)
