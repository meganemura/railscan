import Lean.Data.Json
open Lean
namespace PressRecord
structure Row where
  model : String
  proxy : String
  key : String
  extra : String
  kinds : List String
  targets : List String
  result : String
  tailType : String
  deriving FromJson

def check (r : Row) :=
  r.proxy == r.model ++ "::ActiveRecord_Associations_CollectionProxy" &&
  r.key == "::String" && r.extra == "::String" &&
  !r.kinds.isEmpty && !r.kinds.contains "untyped" &&
  r.kinds == r.targets && r.result == r.model && r.tailType == r.result

inductive Key where
  | sym | str | leaf
  deriving DecidableEq

def merged (base : String) (extra : Option String) (kind : String) : List (Key × String) :=
  [(.sym,base)] ++ extra.toList.map (fun x => (.str,x)) ++ [(.leaf,kind)]

def Fits (r : Row) : Key × String → Prop
  | (.sym,v) => v = r.key
  | (.str,v) => v = r.extra
  | (.leaf,v) => v ∈ r.targets

theorem accepted (ok : check r = true) (kind : k ∈ r.kinds)
    {supplied : Option String} (form : ∀ v ∈ supplied, v = "::String") :
    ∀ x ∈ merged "::String" supplied k, Fits r x := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨⟨⟨⟨_,key⟩,extra⟩,_⟩,_⟩,targets⟩,_⟩,_⟩ := ok
  rw [targets] at kind
  cases supplied with
  | none => simp [merged,Fits,key,kind]
  | some v =>
    have hv := form v (by simp)
    simp [merged,Fits,key,extra,hv,kind]

theorem normal {S V : Type} {s t : S} {v : V} {has : S → V → String → Prop}
    {create : S → List (Key × String) → V → S → Prop}
    (ok : check r = true) (kind : k ∈ r.kinds)
    {supplied : Option String} (form : ∀ v ∈ supplied, v = "::String")
    (api : ∀ args, (∀ x ∈ args, Fits r x) → create s args v t → has t v r.model)
    (run : create s (merged "::String" supplied k) v t) : has t v r.tailType := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  rw [ok.2,ok.1.2]
  apply api _ _ run
  apply accepted _ kind form
  simpa only [check,Bool.and_eq_true,beq_iff_eq] using ok

example (r : Row) (ok : check r = true) :
    ¬ Fits r (.str,"nil") := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  simp [Fits,ok.1.1.1.1.1.2]
#print axioms normal
end PressRecord
def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List PressRecord.Row)
    | throw (IO.userError "bad records")
  IO.println (toJson (rows.map PressRecord.check)).compress
