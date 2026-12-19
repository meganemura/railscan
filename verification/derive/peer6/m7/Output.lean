import ScalarCore
import NullableCore
open Body
namespace Output

structure Row where
  line : Nat
  expr : Expr
  ty : String
  kind : String
  visibility : String
  deriving Lean.FromJson

def ident (s : String) :=
  !s.isEmpty && s.toList.all fun c => c.isAlphanum || c == '_'

def sig (r : Row) (owner name : String) :=
  let vis := if r.visibility == "private" then "private " else ""
  let result := if r.ty.contains "|" then "(" ++ r.ty ++ ")" else r.ty
  r.kind ++ " " ++ owner ++ "\n  " ++ vis ++ "def " ++ name ++ ": () -> " ++ result ++ "\nend\n"

def shape (r : Row) (owner name : String) :=
  ["class","module"].contains r.kind && ["private","public"].contains r.visibility &&
  owner.startsWith "::" && ((owner.splitOn "::").drop 1).all ident &&
  ident ((name.dropSuffix "?").toString) &&
  ["::Integer","::String","bool","::String?","::Leaf?","true | ::String | nil",
    "::Edit | ::Array[::Edit] | nil"].contains r.ty

def rule (r : Row) :=
  if ["bool","::Integer","::String"].contains r.ty then Scalar.checkTy r.ty 32 r.expr
  else Nullable.test r.ty r.expr

def render (slots : List String) (r : Row) : Option String := do
  guard (r.line > 1)
  let line ← slots[r.line-1]?
  let [owner,"false",name,"return",ty] := line.splitOn "\t" | none
  guard (ty == r.ty && shape r owner name && rule r)
  return sig r owner name

def verify (slots : List String) (rows : List Row) (file : String) :=
  slots.length == 944 && (rows.map (·.line)).eraseDups.length == rows.length &&
    match rows.mapM (render slots) with
    | some parts => String.join parts == file
    | none => false

def assumptions (w : World) (cls : V → String → Prop) (r : Row) :=
  Scalar.API w (Scalar.keys 32 r.expr) ∧
  ∀ c l u, r.expr = Choice.branch c l u → Nullable.requires w cls l ∧ Nullable.requires w cls u

def includes (cls : V → String → Prop) (ty : String) (v : V) :=
  if ["bool","::Integer","::String"].contains ty then Scalar.has ty v else Nullable.has cls ty v

theorem one (ok : rule r = true) (api : assumptions w cls r)
    (normal : Allows w fuel r.expr s (.normal v) post)
:
    includes cls r.ty v := by
  unfold includes
  unfold rule at ok
  split at ok
  · rw [ite_eq_left (by assumption)]
    exact Scalar.checked ok api.1 normal
  · rw [ite_eq_right (by assumption)]
    exact Nullable.checked ok api.2 normal

theorem part {slots : List String} {rows : List Row} {pieces : List String}
    (ok : rows.mapM (render slots) = some pieces) (mem : r ∈ rows) :
    ∃ a b piece, pieces = a ++ piece :: b ∧ render slots r = some piece := by
  induction rows generalizing pieces with
  | nil => cases mem
  | cons x xs ih =>
    rw [List.mapM_cons] at ok
    cases h : render slots x <;> rw [h] at ok
    · contradiction
    cases ht : xs.mapM (render slots) <;> rw [ht] at ok
    · contradiction
    cases ok
    rcases List.mem_cons.mp mem with h'|h'
    · subst r; exact ⟨[],_,_,rfl,h⟩
    · obtain ⟨a,b,p,eq,done⟩ := ih ht h'
      subst_vars
      exact ⟨_::a,b,p,rfl,done⟩

theorem whole (ok : verify slots rows file = true) (mem : r ∈ rows)
    (api : assumptions w cls r) (normal : Allows w fuel r.expr s (.normal v) post) :
    ∃ owner name before after,
      (slots[r.line-1]?).map (fun x => x.splitOn "\t") = some [owner,"false",name,"return",r.ty] ∧
      file = before ++ sig r owner name ++ after ∧ includes cls r.ty v := by
  simp only [verify,Bool.and_eq_true] at ok
  have h := ok.2
  split at h
  · rename_i ps eq
    obtain ⟨a,b,p,join,rendered⟩ := part eq mem
    unfold render at rendered
    simp only [Option.bind_eq_some_iff,bind,pure] at rendered
    obtain ⟨_,_,line,atLine,read⟩ := rendered
    split at read
    · rename_i owner name ty splitLine
      simp [guard] at read
      split at read
      · rename_i good
        cases read
        refine ⟨owner,name,String.join a,String.join b,?_,?_,one good.2 api normal⟩
        · simp [atLine,splitLine,good.1.1]
        · rw [← beq_iff_eq.mp h,join,String.join_append,String.join_cons,String.append_assoc]
      · contradiction
    · contradiction
  · contradiction
#print axioms whole
end Output

def main (args : List String) : IO Unit := do
  let d := args.head!
  let raw ← IO.FS.readFile (d ++ "/ledger.json")
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Output.Row))
  let slots ← IO.FS.lines (d ++ "/slots.tsv")
  let file ← IO.FS.readFile (d ++ "/delta.rbs")
  let check := Output.verify slots.toList
  unless check rows file do throw (IO.userError "mismatch")
  if check rows (file ++ "\n") then throw (IO.userError "unexpected bytes")
  for row in rows do
    if check (rows.filter fun r => r.line != row.line) file ||
       check rows (file.replace (" -> " ++ (if row.ty.contains "|" then "(" ++ row.ty ++ ")" else row.ty) ++ "\n") " -> bogus\n") ||
       Output.verify (slots.set! (row.line-1) "missing").toList rows file then
      throw (IO.userError "tamper accepted")
  IO.println rows.length
