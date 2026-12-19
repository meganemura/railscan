import Lean
namespace AttributeReader
inductive Kind where
  | boolean | integer | string
  deriving Lean.FromJson, DecidableEq

structure Field where
  owner : String
  field : String
  kind : Kind
  defaultFalse : Bool
  deriving Lean.FromJson

inductive Value where
  | nil
  | flag (b : Bool)
  | number (n : Int)
  | text (s : String)
  deriving DecidableEq

def base : Kind → String
  | .boolean => "bool"
  | .integer => "::Integer"
  | .string => "::String"

def tag : Value → String
  | .nil => "nil"
  | .flag _ => "bool"
  | .number _ => "::Integer"
  | .text _ => "::String"

-- Explicit normal cast contracts. Integer parsing is an input assumption.
inductive Cast : Kind → Value → Value → Prop where
  | missing : Cast k .nil .nil
  | bool : Cast .boolean (.flag b) (.flag b)
  | int : Cast .integer (.number n) (.number n)
  | str : Cast .string (.text s) (.text s)
  | blank : Cast .integer (.text "") .nil
  | empty : Cast .boolean (.text "") .nil
  | decimal : s.toInt? = some n → Cast .integer (.text s) (.number n)
  | bit : Cast .boolean (.number n) (.flag (n != 0))
  | boolText : s ≠ "" → Cast .boolean (.text s) (.flag b)
  | boolInt : Cast .integer (.flag b) (.number (if b then 1 else 0))
  | stringBit : Cast .string (.flag b) (.text (if b then "t" else "f"))
  | stringNumber : Cast .string (.number n) (.text (toString n))
  | otherInt : s ≠ "" → s.toInt? = none → Cast .integer (.text s) (.number n)

def initial (f : Field) : Value :=
  if f.defaultFalse && f.kind == .boolean then .flag false else .nil

inductive History (f : Field) : List Value → Value → Prop where
  | new : History f [] (initial f)
  | load : Cast f.kind input v → History f [] v
  | store : History f log old → Cast f.kind input v → History f (old :: log) v
  | unchanged : History f log v → History f (v :: log) v

def emit (f : Field) (resolved castStable : Bool) : Option (List String) :=
  if resolved && castStable && (!f.defaultFalse || f.kind == .boolean)
  then some [base f.kind,"nil"] else none

theorem cast (h : Cast k input v) : tag v ∈ [base k,"nil"] := by
  cases h <;> simp [tag,base]

theorem defaultValue (f : Field) : tag (initial f) ∈ [base f.kind,"nil"] := by
  unfold initial
  split
  · next h =>
      have eq : f.kind = .boolean := by simpa using (Bool.and_eq_true_iff.mp h).2
      simp [eq,base,tag]
  · simp [tag]

theorem allReads (ok : emit f a b = some ts) (run : History f log v) :
    ∀ x ∈ v :: log, tag x ∈ ts := by
  unfold emit at ok
  split at ok
  · cases ok
    induction run with
    | new => simpa using defaultValue f
    | load h => simpa using cast h
    | store _ h ih => exact List.forall_mem_cons.mpr ⟨cast h,ih⟩
    | unchanged _ ih => exact List.forall_mem_cons.mpr ⟨ih _ (by simp),ih⟩
  · contradiction

theorem defaultNotInvariant (f : Field) :
    History f [initial f] .nil := .store .new (Cast.missing (k := f.kind))

#print axioms allReads
#print axioms defaultNotInvariant

def domain := ["nil","bool","::Integer","::String"]
def signature (t : String) := "(" ++ t ++ ") -> " ++ t

inductive Write (f : Field) (input : Value) : Value → Value → Prop where
  | normal : Cast f.kind input stored → Write f input stored input

theorem written (ok : emit f a b = some ts) (history : History f log old)
    (run : Write f input stored result) :
    result = input ∧ tag input ∈ domain ∧
    signature (tag input) ∈ domain.map signature ∧
    History f (old :: log) stored ∧ tag stored ∈ ts := by
  cases run with
  | normal h =>
    have inside : tag input ∈ domain := by cases input <;> simp [tag,domain]
    have after := History.store history h
    exact ⟨rfl,inside,List.mem_map_of_mem inside,after,allReads ok after _ (by simp)⟩

example : Write ⟨"Probe","flag",.boolean,true⟩ (.text "") .nil (.text "") :=
  .normal .empty

def writerLine (f : Field) :=
  "  def " ++ f.field ++ "=: " ++ String.intercalate " | " (domain.map signature) ++ "\n"
#print axioms written
end AttributeReader

open AttributeReader
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "attributes.json")) >>= Lean.fromJson? (α := List Field))
  unless fs.length == 11 do throw (IO.userError "inventory")
  let mut output := ""
  for o in (fs.map Field.owner).eraseDups do
    output := output ++ "class " ++ o ++ "\n"
    for f in fs.filter (·.owner == o) do
      let some ts := emit f true true | throw (IO.userError f.field)
      if (emit f false true).isSome || (emit f true false).isSome then throw (IO.userError "cut")
      output := output ++ "  def " ++ f.field ++ ": () -> (" ++ String.intercalate " | " ts ++ ")\n"
      output := output ++ writerLine f
    output := output ++ "end\n"
  IO.FS.writeFile (dir ++ "attributes.rbs") output
