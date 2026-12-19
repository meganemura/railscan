import Control
open Lean Control RubyEval Sigfactory.SourceExits
namespace EffectProbe
structure Case where
  first : String
  second : String
  observed : String
  steps : List String
  after : String
  deriving FromJson

def marker := bytes "@marker"
def query (c : Case) (k : Bytes) (h : Heap) : Outcome × Heap :=
  let first := k == bytes "first"
  let x := if first then c.first else c.second
  let next : Heap := fun obj field =>
    if obj == 0 && field == marker then some (.object (if first then 0 else 1)) else h obj field
  match x with
  | "raise" => (.raised,next)
  | "nil" => (.normal .nilValue,next)
  | "false" => (.normal (.boolean false),next)
  | "0" => (.normal (.object 0),next)
  | "empty" => (.normal (.object 1),next)
  | _ => (.unknown,next)

def verify (c : Case) : Bool :=
  let flow := Flow.guardFalse (bytes "first") (.guardFalse (bytes "second") (.finish (.set key (flag true))))
  let (r,h) := eval (query c) ⟨0,.nilValue⟩ (fun _ _ => none) flow
  let steps := match h 0 marker with
    | some (.object 0) => ["first"]
    | some (.object 1) => ["first","second"]
    | _ => []
  let post := ((h 0 key).map label).getD "unset"
  c.steps == steps && post == c.after && match r with
    | .early (.boolean false) => c.observed == "false"
    | .last (.boolean true) => c.observed == "true"
    | .raised => c.observed == "RuntimeError"
    | _ => false
end EffectProbe
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "probes")
  let tests ← IO.ofExcept (fromJson? (α := List EffectProbe.Case) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (tests.map EffectProbe.verify)).compress
