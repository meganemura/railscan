import Lean.Data.Json
import ScanYield
namespace DocumentFlow
open ScanYield

inductive Input where
  | omitted | literal | json | unknown
  deriving Lean.FromJson

def accepts : Input → Bool
  | .unknown => false
  | _ => true

inductive Supply : Input → Option V → Prop where
  | omit : Supply .omitted none
  | literal : Supply .literal (some (.str text))
  | json : Supply .json (some (.str text))
  | opaque : Supply .unknown value

def Stored (docs : String → Option V) :=
  ∀ url v, docs url = some v → Text v

inductive Built : (String → Option V) → Prop where
  | empty : Built (fun _ => none)
  | register {url encoded : String} : Built docs → accepts source = true →
      Supply source body →
      Built (fun key => if key = url then some (body.getD (.str encoded)) else docs key)

theorem invariant {docs} (run : Built docs) : Stored docs := by
  induction run with
  | empty => intro url v eq; cases eq
  | register old ok src ih =>
    intro url v eq
    dsimp only at eq
    split at eq
    · cases src <;> simp [accepts] at ok eq <;> subst v <;> exact ⟨_,rfl⟩
    · exact ih url v eq

theorem requested {docs} (run : Built docs) (url : String) :
    Text ((docs url).getD (.str "")) := by
  cases eq : docs url with
  | none => exact ⟨_,rfl⟩
  | some v => exact invariant run url v eq

theorem chunks {docs url xs args r} {S : Type} {s t : S}
    {block : V → S → Control → S → Prop}
    (built : Built docs)
    (scan : Text ((docs url).getD (.str "")) → Strings xs)
    (run : Each block xs s args r t) : Strings args :=
  arguments (scan (requested built url)) run
#print axioms chunks
end DocumentFlow
open Lean DocumentFlow
def main (args : List String) : IO Unit := do
  let .ok sites := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Input)
    | throw (IO.userError "bad source")
  IO.println (toJson (sites.map accepts)).compress
