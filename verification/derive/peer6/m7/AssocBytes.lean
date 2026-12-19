import AssocLower
namespace AssocBytes
open AssocChain AssocLower

structure Header where
  slot : Nat
  owner : String
  name : String
  inputs : List String

def headers : List Header :=
  [⟨935,"Story","headline?",[]⟩,⟨936,"Story","subhead?",[]⟩,
   ⟨937,"Story","headline",[]⟩,⟨998,"Tag","category_name",[]⟩,
   ⟨1000,"Tag","category_name=",["String"]⟩,⟨1023,"Topic","headline",[]⟩,
   ⟨1032,"Topic","merged_into_action",[]⟩,⟨1035,"Topic","take",["Story","String"]⟩]

def decode : String → Option Ty
  | "bool" => some .bool
  | "::String" => some (.obj "String")
  | "::String?" => some (.opt "String")
  | "::Topic?" => some (.opt "Topic")
  | "::Story?" => some (.opt "Story")
  | "::Category?" => some (.opt "Category")
  | _ => none

def parse (h : Header) (line : String) : Option Ty := do
  let args := String.intercalate ", " (h.inputs.map ("::" ++ ·))
  let choices := ["bool","::String","::String?","::Topic?","::Story?","::Category?"]
  let right ← choices.find? (fun ty => line == s!"  def {h.name}: ({args}) -> {ty}")
  decode right

def check (h : Header) (tree : Raw) (line : String) :=
  match parse h line, infer baseline (lower tree) with
  | some t, some u => decide (t = u)
  | _, _ => false

variable {S : Type} {read : S → String → Value → S → Prop}
theorem verified (env : ∀ s k v t ty, baseline k = some ty → read s k v t → fits ty v)
    (ok : check h tree line = true) (run : Run read s tree v t) :
    ∃ ty, parse h line = some ty ∧ fits ty v := by
  unfold check at ok
  split at ok
  · rename_i a b pa pb
    have same : a = b := of_decide_eq_true ok
    exact ⟨b,same ▸ pa,resultBound env run pb⟩
  · contradiction

def all : List Header → List (Nat × Raw) → List String → Bool
  | [],[],[""] => true
  | h::hs,(i,tree)::rs,decl::line::"end"::ls =>
    h.slot == i && decl == "class ::" ++ h.owner && check h tree line && all hs rs ls
  | _,_,_ => false

#print axioms verified
inductive Certified (read : S → String → Value → S → Prop) :
    List Header → List (Nat × Raw) → List String → Prop
  | empty : Certified read [] [] [""]
  | cons (h : Header) (tree : Raw) (line : String) (ty : Ty)
      (parsed : parse h line = some ty)
      (bound : ∀ s v t, Run read s tree v t → fits ty v)
      (tail : Certified read hs rs ls) :
      Certified read (h::hs) ((h.slot,tree)::rs) (("class ::" ++ h.owner)::line::"end"::ls)

theorem file (env : ∀ s k v t ty, baseline k = some ty → read s k v t → fits ty v)
    (ok : all hs rs ls = true) : Certified read hs rs ls := by
  induction hs generalizing rs ls with
  | nil =>
    unfold all at ok
    split at ok <;> try contradiction
    · exact .empty
  | cons h hs ih =>
    unfold all at ok
    split at ok <;> try contradiction
    · rename_i eq
      cases eq
      simp only [Bool.and_eq_true,beq_iff_eq] at ok
      obtain ⟨⟨⟨rfl,rfl⟩,head⟩,tail⟩ := ok
      unfold check at head
      split at head
      · rename_i a b pa pb
        have same : a = b := of_decide_eq_true head
        exact .cons _ _ _ b (same ▸ pa) (fun _ _ _ run => resultBound env run pb) (ih tail)
      · contradiction
#print axioms file
end AssocBytes
open AssocBytes
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let rs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc_raw.json")) >>= Lean.fromJson? (α := List (Nat × AssocLower.Raw)))
  let prior ← IO.FS.readFile (dir ++ "poly_cache.rbs")
  let full ← IO.FS.readFile (dir ++ "assoc_chain0.rbs")
  unless full.startsWith prior do throw (IO.userError "base")
  let text := (full.drop prior.length).toString
  unless all headers rs (text.splitOn "\n") do throw (IO.userError "declarations")
  for (a,b) in [("::Topic?","::Topic"),("::Story?","::Tag?"),("take:","give:"),
      ("::Story, ::String","::String, ::Story"),("class ::Tag","class ::Story"),
      ("bool","untyped"),("::Category?","::String")] do
    let mutated := text.replace a b
    if all headers rs (mutated.splitOn "\n") then throw (IO.userError a)
  IO.println "eight decoded declarations, seven mutations rejected"
