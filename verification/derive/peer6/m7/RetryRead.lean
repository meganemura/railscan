import RetryExit
namespace RetryRead
open RetryExit

def body (owner : String) :=
  "  def create_code\n    10.times do\n      self.code = Utils.random_str(15)\n" ++
  "      return unless " ++ owner ++ ".exists?(code: code)\n    end\n" ++
  "    raise \"too many hash collisions\"\n  end\n"

def declaration (owner : String) :=
  "class ::" ++ owner ++ "\n  def create_code: () -> (nil)\nend\n"

def unique (text part : String) := (text.splitOn ("\n" ++ part)).length == 2

def check (owner src sig : String) :=
  ["Invitation","InvitationRequest"].contains owner &&
  src.startsWith ("class " ++ owner ++ " < ApplicationRecord\n") &&
  unique src (body owner) && unique sig (declaration owner)

theorem linked {S V : Type} {a : S → Option (Bool × S) → Prop}
    {nilValue v : V} {s t : S} (ok : check owner src sig = true)
    (run : Method a nilValue (fun _ _ _ => False) 10 s v t) :
    unique src (body owner) = true ∧ unique sig (declaration owner) = true ∧ v = nilValue := by
  simp only [check,Bool.and_eq_true] at ok
  exact ⟨ok.1.2, ok.2, createCode run⟩

#print axioms linked
end RetryRead

def main (args : List String) : IO Unit := do
  let sig ← IO.FS.readFile args[0]!
  for (owner,path) in [("Invitation",args[1]!),("InvitationRequest",args[2]!)] do
    let src ← IO.FS.readFile path
    let test := RetryRead.check owner
    unless test src sig do throw (IO.userError owner)
    for bad in [src.replace "return unless" "break unless",
        src.replace "raise \"too many hash collisions\"" "42", src ++ src] do
      if test bad sig then throw (IO.userError "source mutation")
    for bad in [sig.replace "create_code: () -> (nil)" "create_code: () -> bool",
        sig ++ sig, sig.replace ("class ::" ++ owner ++ "\n") "class ::Other\n"] do
      if test src bad then throw (IO.userError "signature mutation")
    IO.println owner
