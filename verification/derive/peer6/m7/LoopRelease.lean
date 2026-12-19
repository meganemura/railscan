import LoopCleanup
import LoopLookup
namespace LoopRelease
open LoopLookup

structure Binding where
  receiver : String
  owner : String
  name : String
  nestedOwner : String
  nestedName : String
  outerSha : String
  innerSha : String
  outerLine : Nat
  innerLine : Nat
  deriving DecidableEq, Lean.FromJson

structure Claim where
  expected : Binding
  observed : Option Binding
  site : Site
  deriving Lean.FromJson

def valid (c : Claim) :=
  decide (c.observed = some c.expected) &&
    c.expected.owner == c.site.owner &&
    c.expected.name == c.site.name &&
    c.expected.nestedOwner == "::ActiveSupport::Testing::ConstantLookup::ClassMethods" &&
    c.expected.nestedName == "determine_constant_from_test_name"

def release (c : Claim) := if valid c then emit c.site else none

theorem exactBinding (h : release c = some ty) :
    c.observed = some c.expected ∧ emit c.site = some ty := by
  unfold release at h
  split at h
  · rename_i a
    simp [valid] at a
    exact ⟨a.1.1.1.1,h⟩
  · contradiction
#print axioms exactBinding
end LoopRelease

namespace LoopRelease
theorem result (h : release c = some ty)
    (run : LoopCleanup.execute c.site xs = some v) :
    c.observed = some c.expected ∧ LoopLookup.denotes ty v :=
  ⟨(exactBinding h).1,LoopCleanup.checked run (exactBinding h).2⟩
#print axioms result
end LoopRelease

open LoopRelease
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "claims.json")) >>= Lean.fromJson? (α := List Claim))
  unless cs.length == 5 && cs.all valid do throw (IO.userError "baseline")
  for n in [:7] do
    let mut text := ""
    for (c,j) in cs.zipIdx do
      let b := c.expected
      for alt in [{b with innerLine := 0},{b with outerLine := 0},{b with innerSha := ""},{b with outerSha := ""},{b with receiver := ""},
                  {b with nestedName := ""},{b with owner := ""},{b with name := ""}] do
        if (release {c with observed := some alt}).isSome then throw (IO.userError "drift")
      let x := if n == 6 then {c with observed := none}
               else if n == j then {c with observed := some {b with nestedOwner := "::Changed"}}
               else c
      if let some ty := release x then
        text := text ++ s!"module {c.site.owner}\n  def {c.site.name}: (::String) -> {ty}\nend\n"
    IO.FS.writeFile (dir ++ s!"live{n}.rbs") text
