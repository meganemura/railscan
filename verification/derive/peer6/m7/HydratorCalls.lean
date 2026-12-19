import AliasSnapshot
namespace HydratorCalls
inductive Kind where
  | array | plain | grouped
  deriving DecidableEq
inductive Value where
  | int | flag | counts
  deriving DecidableEq
inductive Method where
  | size | length | empty | any
  deriving DecidableEq

-- Normal zero-argument block-free receiver contracts.
inductive Target : Kind → Method → Value → Prop where
  | len : Target k .length .int
  | empty : Target k .empty .flag
  | any : Target k .any .flag
  | size : Target k .size .int
  | group : Target .grouped .size .counts

def alternatives (ks : List Kind) : Method → List Value
  | .empty | .any => [.flag]
  | .length => [.int]
  | .size => if ks.contains .grouped then [.int,.counts] else [.int]

theorem forward (allowed : k ∈ ks) (normal : Target k m v) :
    v ∈ alternatives ks m := by
  cases normal <;> simp [alternatives,allowed] <;> try split <;> simp

theorem strictSize (ks : List Kind) :
    (∀ k ∈ ks, ∀ v, Target k .size v → v = .int) ↔ Kind.grouped ∉ ks := by
  constructor
  · intro h g
    cases h _ g _ .group
  · intro h k hk v ret
    cases ret with
    | size => rfl
    | group => contradiction

open AliasSnapshot
theorem copiedLength {V : Type} {api : Nat → V → Prop} {integer : V → Prop}
    {t : Table} {es : List Edit} {v : V}
    (contract : ∀ x, api 1 x → integer x) (reader : t "size" = some 1)
    (stable : ∀ e ∈ es, changes "length" e = false)
    (lookup : es.foldl edit (edit t (.copy "length" "size")) "length" = some d)
    (run : api d v) : integer v := by
  rw [snapshot reader stable] at lookup
  cases lookup
  exact contract _ run

def render : List Value → Option String
  | [.int] => some "::Integer"
  | [.flag] => some "bool"
  | _ => none

def label : Method → String
  | .size => "size"
  | .length => "length"
  | .empty => "empty?"
  | .any => "any?"

#print axioms copiedLength
#print axioms strictSize
#print axioms forward
end HydratorCalls

open HydratorCalls
def main (args : List String) : IO Unit := do
  for (name,ks) in [("general",[Kind.array,.plain,.grouped]),("plain",[Kind.array,.plain])] do
    let mut text := "class ::CommentVoteHydrator\n"
    for m in [Method.size,.length,.empty,.any] do
      if let some ty := render (alternatives ks m) then
        text := text ++ s!"  def {label m}: () -> {ty}\n"
    text := text ++ "end\nclass ::CommentVoteHydrator::StoryThreadWindow\n  def length: () -> ::Integer\nend\n"
    IO.FS.writeFile (args.head! ++ "/" ++ name ++ "_calls.rbs") text

namespace HydratorCalls
def denotes (ty : String) (v : Value) :=
  ty = "::Integer" ∧ v = .int ∨ ty = "bool" ∧ v = .flag

theorem generated (allowed : k ∈ ks) (normal : Target k m v)
    (out : render (alternatives ks m) = some ty) : denotes ty v := by
  cases normal <;> by_cases group : Kind.grouped ∈ ks <;> simp_all [alternatives,render,denotes]

#print axioms generated
end HydratorCalls
