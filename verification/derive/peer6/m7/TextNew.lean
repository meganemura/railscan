import PlainNewCore
open Lean
namespace TextNew

structure Row where
  ctor : PlainNew.Entry
  source : String
  accepted : List String
  raises : Bool
  deriving FromJson

def check (r : Row) :=
  PlainNew.check r.ctor && r.source == "::String" &&
  (r.accepted.contains "::String" || r.accepted.contains "::string") &&
  (!r.raises || r.ctor.owner == "::NotImplementedError")

theorem argument (ok : check r = true) :
    r.source = "::String" ∧ ("::String" ∈ r.accepted ∨ "::string" ∈ r.accepted) := by
  simp only [check,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,List.contains_iff_mem] at ok
  exact ⟨ok.1.1.2,ok.1.2⟩

-- The inner constructor can return normally even when raise cannot.
inductive Exit (V : Type) where
  | value (v : V)
  | raised (v : V)

def finish (r : Row) (v : V) : Exit V :=
  if r.raises then .raised v else .value v

theorem outcome {S V : Type} {s t : S} {v : V}
    {alloc : S → V → S → Prop} {init : S → V → V → S → Prop}
    {has : S → V → String → Prop}
    (ok : check r = true)
    (fresh : ∀ s v u, alloc s v u → has u v r.ctor.owner)
    (keep : ∀ u v x t, has u v r.ctor.owner → init u v x t → has t v r.ctor.owner)
    (run : PlainNew.New alloc init s v t) :
    (∀ ty ∈ r.ctor.results, has t v ty) ∧
    (r.raises = true → ∀ w, finish r v ≠ .value w) := by
  simp only [check,Bool.and_eq_true] at ok
  exact ⟨(PlainNew.result ok.1.1.1 fresh keep run).2,by intro h w; simp [finish,h]⟩
#print axioms argument
#print axioms outcome
end TextNew

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List TextNew.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map TextNew.check)).compress
