import Lean.Data.Json
namespace HelperLookup

inductive Cell where
  | absent | found (owner : String) | opaque
  deriving Lean.FromJson

def resolve : List Cell → Option String
  | .absent :: rest => resolve rest
  | .found o :: _ => some o
  | _ => none

-- Some unobserved methods might shadow a later one. Only a known miss
-- authorizes skipping a cell. The tail models any uninspected ancestry.
inductive Realizes : List Cell → List (Option String) → Prop where
  | tail : Realizes [] rest
  | miss : Realizes xs ys → Realizes (.absent :: xs) (none :: ys)
  | hit : Realizes xs ys → Realizes (.found o :: xs) (some o :: ys)
  | unknown : Realizes xs ys → Realizes (.opaque :: xs) (v :: ys)

def first : List (Option String) → Option String
  | [] => none
  | none :: rest => first rest
  | some o :: _ => some o

theorem sound {xs ys o} (h : resolve xs = some o) (sim : Realizes xs ys) :
    first ys = some o := by
  induction sim with
  | tail | unknown => cases h
  | hit => exact h
  | miss _ ih => exact ih h

structure Row where
  expected : String
  contexts : List (List Cell)
  deriving Lean.FromJson

def check (r : Row) := !r.contexts.isEmpty &&
  r.contexts.all (fun xs => resolve xs == some r.expected)

theorem every {r xs ys} (ok : check r = true) (site : xs ∈ r.contexts)
    (sim : Realizes xs ys) : first ys = some r.expected := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,beq_iff_eq] at ok
  exact sound (ok.2 xs site) sim

example : Realizes [.opaque,.found "A"] [some "B",some "A"] :=
  .unknown (.hit .tail)
example : resolve [.opaque,.found "A"] = none := rfl
example : resolve [.found "A",.opaque] = some "A" := rfl
#print axioms every
end HelperLookup
open Lean HelperLookup
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List Row)
    | throw (IO.userError "invalid lookup")
  IO.println (toJson (rows.map check)).compress
