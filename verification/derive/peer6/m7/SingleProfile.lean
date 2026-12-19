import Lean.Data.Json
open Lean
namespace SingleProfile
structure Row where
  actual : List String
  allowed : List String
  kwargs : List (String × String)
  required : List (String × String)
  owner : String
  result : String
  deriving FromJson

def check (r : Row) :=
  !r.actual.isEmpty && !r.allowed.contains "untyped" &&
  r.actual.all r.allowed.contains && r.kwargs == r.required &&
  decide (r.required.map Prod.fst).Nodup && r.owner == r.result

def Satisfies (has : V → String → Prop) (v : V) (xs : List String) :=
  ∃ t ∈ xs, has v t

theorem normal {V S : Type} {s u t : S} {x v : V}
    {has : S → V → String → Prop} {call : S → V → S → V → Prop}
    (ok : check r = true) (source : Satisfies (has s) x r.actual)
    (stable : ∀ ty ∈ r.actual, has s x ty → has u x ty)
    (api : Satisfies (has u) x r.allowed → r.kwargs = r.required →
      call u x t v → has t v r.owner)
    (run : call u x t v) : has t v r.result := by
  simp only [check,Bool.and_eq_true,beq_iff_eq,List.all_eq_true,List.contains_iff_mem] at ok
  obtain ⟨ty,m,h⟩ := source
  rw [← ok.2]
  exact api ⟨ty,ok.1.1.1.2 _ m,stable _ m h⟩ ok.1.1.2 run
#print axioms normal
end SingleProfile
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List SingleProfile.Row)
    | throw (IO.userError "bad profiles")
  IO.println (toJson (rows.map SingleProfile.check)).compress
