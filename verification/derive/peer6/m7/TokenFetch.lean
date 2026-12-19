import Lean
namespace TokenFetch
structure Comment where
  id : Option Int
  body : String
structure Token where
  comment : Comment
  tokens : List String
abbrev Row := Int × String
abbrev Groups := Option Int → Option (List String)
def add (row : Row) (tail : Groups) : Groups := fun k =>
  if some row.1 = k then some (row.2 :: (tail k).getD []) else tail k

def fetch (rows : List Row) (key : Option Int) :=
  ((rows.foldr add (fun _ => none)) key).getD []

theorem grouped (rows : List Row) :
    fetch rows k = (rows.filter (fun r => some r.1 == k)).map Prod.snd := by
  induction rows with
  | nil => rfl
  | cons r rs ih =>
    unfold fetch at *
    by_cases h : some r.1 = k <;> simp [add,h,ih]

def tokenize (cs : List Comment) (rows : List Row) :=
  cs.map fun c => Token.mk c (fetch rows c.id)

theorem preserves (cs : List Comment) (rows : List Row) :
    (tokenize cs rows).map Token.comment = cs := by
  simp [tokenize,Function.comp_def]

theorem readers (mem : v ∈ tokenize cs rows) :
    v.comment ∈ cs ∧ v.tokens = (rows.filter (fun r => some r.1 == v.comment.id)).map Prod.snd := by
  obtain ⟨c,inside,rfl⟩ := List.mem_map.mp mem
  exact ⟨inside,grouped rows⟩

theorem emptyDefault (missing : ∀ r ∈ rows, some r.1 ≠ k) : fetch rows k = [] := by
  rw [grouped]
  simp [List.filter_eq_nil_iff]
  exact fun a b h => missing (a,b) h
#print axioms preserves
#print axioms readers
#print axioms emptyDefault
end TokenFetch

open TokenFetch
inductive Ty where
  | comment | strings
def typeName : Ty → String
  | .comment => "::Comment"
  | .strings => "::Array[::String]"
def lookup : String → Option Ty
  | "comment" => some .comment
  | "tokens" => some .strings
  | _ => none
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fields ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "token_fields.json")) >>= Lean.fromJson? (α := List String))
  unless fields == ["comment","tokens"] do throw (IO.userError "order")
  let mut text := "class ::Comment::Tokens < ::Data\n"
  for field in fields do
    let some ty := lookup field | throw (IO.userError "member")
    text := text ++ "  def " ++ field ++ ": () -> " ++ typeName ty ++ "\n"
  IO.FS.writeFile (dir ++ "token_readers.rbs") (text ++ "end\n")

inductive ReadValue where
  | comment (c : Comment)
  | strings (xs : List String)
def actual : ReadValue → Ty
  | .comment _ => .comment
  | .strings _ => .strings

inductive Access (v : Token) : String → ReadValue → Prop where
  | first : Access v "comment" (.comment v.comment)
  | second : Access v "tokens" (.strings v.tokens)

theorem atConstruction (mem : v ∈ tokenize cs rows) (read : Access v field value) :
    lookup field = some (actual value) ∧ v.comment ∈ cs ∧
    v.tokens = (rows.filter (fun r => some r.1 == v.comment.id)).map Prod.snd := by
  refine ⟨?_,readers mem⟩
  cases read <;> rfl
#print axioms atConstruction
