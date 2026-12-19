import Lean.Data.Json
namespace GuardYield
inductive Site where
  | cached | around | create
  deriving Lean.FromJson
inductive Run : Site → List String → String → Prop where
  | blank : Run .cached [] "false"
  | absent : Run .cached [] "true"
  | present : Run .cached ["::String"] "true"
  | bump : t ∈ ["true","false"] → Run .around [] t
  | preview : Run .create [] "::String"
  | render : Run .create [] "::String"
  | redirect : Run .create [] "::Integer"
  | commit : t ∈ ["::CreateStoryCardJob","false"] → Run .create [] t
  | rollback : Run .create [] "nil"

structure Decoded where
  site : Site
  block : String
  results : List String
deriving Lean.FromJson

def mode : Site → String
  | .cached => "optionalString"
  | .around => "requiredEmpty"
  | .create => "none"

def types : Site → List String
  | .cached | .around => ["true","false"]
  | .create => ["::String","::Integer","::CreateStoryCardJob","false","nil"]

def check (d : Decoded) :=
  d.block == mode d.site && (types d.site).all d.results.contains

theorem sound (ok : check d = true) (h : Run d.site args t) :
    t ∈ d.results ∧ (args ≠ [] → d.block = "optionalString" ∧ args = ["::String"]) := by
  simp [check] at ok
  generalize d.site = site at *
  cases h <;> simp [types, mode] at * <;> grind

theorem rollbackRequired (all : ∀ args t, Run .create args t → t ∈ (result : List String)) :
    "nil" ∈ result := all _ _ .rollback
end GuardYield
#print axioms GuardYield.sound
#print axioms GuardYield.rollbackRequired
open Lean GuardYield
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Decoded)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map check)).compress
