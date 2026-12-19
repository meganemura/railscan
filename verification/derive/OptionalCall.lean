import Lean.Data.Json
namespace OptionalCall
structure Sig where
  first : List String
  second : List String
  optional : Bool
deriving Lean.FromJson

structure Site where
  first : List String
  supplied : Option String
deriving Lean.FromJson

inductive Bind (s : Site) (fallback : String) : String → String → Prop where
  | explicit : a ∈ s.first → s.supplied = some b → Bind s fallback a b
  | omitted : a ∈ s.first → s.supplied = none → Bind s fallback a fallback

def check (d : Sig) (s : Site) (fallback : String) : Bool :=
  s.first.all d.first.contains &&
    (s.supplied.isSome || d.optional) &&
    d.second.contains (s.supplied.getD fallback)

theorem sound (ok : check d s fallback = true) (h : Bind s fallback a b) :
    a ∈ d.first ∧ b ∈ d.second ∧ (s.supplied = none → d.optional = true) := by
  cases h with
  | explicit m eq =>
    simp [check, eq] at ok
    exact ⟨ok.1 _ m, ok.2, by simp [eq]⟩
  | omitted m eq =>
    simp [check, eq] at ok
    exact ⟨ok.1.1 _ m, ok.2, fun _ => ok.1.2⟩
end OptionalCall
#print axioms OptionalCall.sound
open Lean OptionalCall
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok pairs := Json.parse data >>= fromJson? (α := List (Sig × Site × String))
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (pairs.map fun (d,s,f) => check d s f)).compress
