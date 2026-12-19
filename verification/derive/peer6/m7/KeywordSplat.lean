import DocumentArrayCore
open Lean
namespace KeywordSplat
abbrev Fields := List (String × String)
structure Row where
  supplied : Fields
  required : Fields
  optional : Fields
  owner : String
  element : String
  deriving FromJson

def unique (xs : Fields) := decide (xs.map Prod.fst).Nodup

def check (r : Row) := unique r.supplied && unique (r.required ++ r.optional) &&
  r.required.all r.supplied.contains &&
  r.supplied.all (fun x => (r.required ++ r.optional).contains x && x.2 != "untyped") &&
  r.owner == r.element

def Fits (has : V → String → Prop) (xs : List (String × V)) (f : String × String) :=
  ∃ v, (f.1,v) ∈ xs ∧ has v f.2

def Record (has : V → String → Prop) (xs : List (String × V)) (fs : Fields) :=
  (xs.map Prod.fst).Nodup ∧ (∀ f ∈ fs, Fits has xs f) ∧
    ∀ x ∈ xs, ∃ t, (x.1,t) ∈ fs ∧ has x.2 t

def Callable (has : V → String → Prop) (xs : List (String × V)) (r : Row) :=
  (xs.map Prod.fst).Nodup ∧ (∀ f ∈ r.required, Fits has xs f) ∧
    ∀ x ∈ xs, ∃ t, (x.1,t) ∈ r.required ++ r.optional ∧ has x.2 t

theorem bind (ok : check r = true) (recOK : Record has xs r.supplied) :
    Callable has xs r := by
  simp only [check,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at ok
  refine ⟨recOK.1,fun f m => recOK.2.1 f (ok.1.1.2 f m),?_⟩
  intro x m
  obtain ⟨t,mem,h⟩ := recOK.2.2 x m
  exact ⟨t,(ok.1.2 _ mem).1,h⟩

theorem output {V : Type} {has : V → String → Prop} {v : V}
    {normalize : Json → Option (List (String × V))} {make : List (String × V) → V}
    (ok : check r = true)
    (guard : ∀ x y, normalize x = some y → DocumentArray.object x = true)
    (norm : ∀ x y, normalize x = some y → Record has y r.supplied)
    (ctor : ∀ y, Callable has y r → has (make y) r.owner)
    (member : v ∈ ((DocumentArray.entries env db).filterMap normalize).map make) :
    has v r.element := by
  obtain ⟨x,y,_,_,h,rfl,_⟩ := DocumentArray.origin guard member
  have eq : r.owner = r.element := by
    simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
    exact ok.2
  rw [← eq]
  exact ctor _ (bind ok (norm x y h))
#print axioms output
end KeywordSplat

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List KeywordSplat.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map KeywordSplat.check)).compress
