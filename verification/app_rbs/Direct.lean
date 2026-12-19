import Predicate
import Lean.Data.Json
namespace AppRBS.Direct
open AppRBS.Predicate

structure Row where
  owner : String
  method : String
  api : String
  file : String
  digest : String
  span : Nat × Nat
  required : List String
  accepted : Bool
  conditional : String
  missing : List String
  deriving Lean.FromJson

def needs (bang : Bool) := ["wrapper","receiver","lexical_scope","relation_scope","hit","reentry",
  if bang then "raise_on_miss" else "nil_on_miss"]

def result (owner : String) (bang : Bool) := if bang then owner else owner ++ " | nil"

def header (m arg : String) := "def self." ++ m ++ "(" ++ arg ++ ")"
def source (m key : String) (bang : Bool) :=
  header m key ++ "\n    " ++
  (if bang then "find_by! " ++ key ++ ":" else "find_by(" ++ key ++ ": " ++ key ++ ")") ++
  "\n  end"

def fits (row : Row) (body key : String) (bang : Bool) :=
  !row.accepted && row.missing.isEmpty && row.required == needs bang &&
  row.api == (if bang then "find_by!" else "find_by") &&
  body == source row.method key bang && row.conditional == result row.owner bang

-- The method text and required obligations are checked independently.
-- The owner, lexical binding, entry set, and the Rails behavior of the
-- executed code still require evidence from the target.
theorem bound {row body key bang out}
    (ok : fits row body key bang = true) (path : Finder.Run bang true out) :
    body = source row.method key bang ∧ row.conditional = result row.owner bang ∧
    Finder.allowed bang out := by
  simp only [fits,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨ok.1.2,ok.2,Finder.sound path rfl⟩

-- Compare the normal values of the public API model to the claimed
-- result. In particular a miss never witnesses nil for the bang form.
inductive Atom where
  | object | null | other
  deriving DecidableEq

def project : Finder.Outcome → Option Atom
  | .record _ _ => some .object
  | .absent => some .null
  | .raised => none
  | .other => some .other

def members (owner text : String) (a : Atom) : Prop :=
  (text = owner ∧ a = .object) ∨
  (text = owner ++ " | nil" ∧ (a = .object ∨ a = .null))

theorem exactNormal {row body key bang} (ok : fits row body key bang = true)
    (a : Atom) :
    members row.owner row.conditional a ↔
      ∃ out, Finder.Run bang true out ∧ project out = some a := by
  have neq : row.owner ≠ row.owner ++ " | nil" := by
    intro e
    have eq := congrArg String.length e
    simp at eq
  have text := (bound ok (.hit true true)).2.1
  rw [text]
  constructor
  · intro mem
    cases bang <;> simp [members,result,neq,Ne.symm neq] at mem
    · rcases mem with rfl | rfl
      · exact ⟨_,.hit false false,rfl⟩
      · exact ⟨_,.miss,rfl⟩
    · subst a; exact ⟨_,.hit false false,rfl⟩
  · rintro ⟨out,path,h⟩
    have lim := Finder.sound path rfl
    cases out <;> cases bang <;> simp_all [Finder.allowed,project,members,result]

theorem missing {bang facts} (lost : covers facts (needs bang) = false) :
    ∃ out, Finder.Run bang (covers facts (needs bang)) out ∧ ¬Finder.allowed bang out := by
  rw [lost]
  exact ⟨.other,.unknown _,by simp [Finder.allowed]⟩

def check (r : Row) (bytes : ByteArray) : Bool := Id.run do
  let (lo,hi) := r.span
  if !(lo < hi && hi ≤ bytes.size) then return false
  let some body := String.fromUTF8? (bytes.extract lo hi) | return false
  let some first := (body.splitOn "\n").head? | return false
  let [_,tail] := first.splitOn "(" | return false
  let k := (tail.dropEnd 1).toString
  if k.isEmpty || !(k.toList.all fun c => c.isLower || c == '_') then return false
  let bang := r.api == "find_by!"
  return fits r body k bang &&
    r.required.all (fun name => !covers (r.required.erase name) (needs bang)) &&
    !fits r (body ++ " ") k bang &&
    !fits {r with accepted := true} body k bang &&
    !fits {r with api := "send"} body k bang &&
    !fits {r with conditional := "untyped"} body k bang

#print axioms exactNormal
#print axioms missing
end AppRBS.Direct

open Lean AppRBS.Direct
def main (args : List String) : IO Unit := do
  let [file,root] := args | throw (IO.userError "expected JSON and root")
  let j ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  let rows ← IO.ofExcept (fromJson? (α := List Row) j)
  unless rows.length == 6 do throw (IO.userError "incomplete inventory")
  for r in rows do
    unless r.file.startsWith "app/models/" && !(r.file.contains "..") do
      throw (IO.userError "unsupported path")
    let bytes ← IO.FS.readBinFile (root ++ "/" ++ r.file)
    unless check r bytes do throw (IO.userError r.file)
  IO.println "Six conditional direct wrappers checked"
