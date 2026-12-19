import Lean.Data.Json
namespace TagForward
structure Decoded where
  optional : List (List String)
  results : List String
  defaults : List String
deriving Lean.FromJson

def inputs := [["nil","text","symbol"],["nil","link"],["true","false"],["true","false"]]
def defaults := ["nil","nil","true","true"]
def result (bound : List String) :=
  if bound.head? = some "nil" then "builder" else "buffer"

def check (d : Decoded) : Bool :=
  d.optional == inputs && d.defaults == defaults &&
  d.results.contains "builder" && d.results.contains "buffer"

-- The wrapper binds defaults first. A bare super passes the resulting locals.
def bind (args ds : List String) := args ++ ds.drop args.length

inductive Fits : List String → List (List String) → Prop where
  | empty : Fits [] []
  | arg : a ∈ domain → Fits rest ds → Fits (a :: rest) (domain :: ds)
inductive Supplied : List String → List (List String) → Prop where
  | stop : Supplied [] ds
  | arg : a ∈ domain → Supplied rest ds → Supplied (a :: rest) (domain :: ds)

theorem complete (argsOk : Supplied args domains) (dsOk : Fits ds domains) :
    Fits (bind args ds) domains := by
  induction argsOk generalizing ds with
  | stop => simpa [bind] using dsOk
  | arg h _ ih =>
    cases dsOk with
    | arg _ tail => simpa [bind] using Fits.arg h (ih tail)

theorem defaultsOk : Fits defaults inputs :=
  .arg (by decide) (.arg (by decide) (.arg (by decide) (.arg (by decide) .empty)))


theorem sound (ok : check d = true) (args : List String)
    (typed : Supplied args inputs) :
    Fits (bind args d.defaults) d.optional ∧
    result (bind args d.defaults) ∈ d.results := by
  simp [check] at ok
  rw [ok.1.1.1,ok.1.1.2]
  refine ⟨complete typed defaultsOk,?_⟩
  unfold result
  split
  · exact ok.1.2
  · exact ok.2

example : (bind ["symbol"] defaults)[2]? = some "true" := rfl
example : (bind ["symbol"] ["nil","nil","false","true"])[2]? = some "false" := rfl
end TagForward
#print axioms TagForward.sound
open Lean TagForward
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ds := Json.parse data >>= fromJson? (α := List Decoded)
    | throw (IO.userError "invalid certificate")
  IO.println (toJson (ds.map check)).compress
