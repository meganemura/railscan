import Send
open Body
namespace Parameters

inductive Api where
  | permit | merge | expectOne
  deriving BEq, DecidableEq

def name := "::ActionController::Parameters"

def symbol : Expr → Bool
  | .node "sym" _ [] => true
  | _ => false

-- Reject scalar expect, multiple keys and array-of-record filters.
def classify (method : String) (args : List Expr) : Option Api :=
  match method,args with
  | "permit", _::_ => some .permit
  | "merge", [.node "kwargs" _ [.node "sym" _ [],_]] => some .merge
  | "expect", [.node "kwargs" _ [.node "sym" _ [],.node "array" _ fields]] =>
    if !fields.isEmpty && fields.all symbol then some .expectOne else none
  | _,_ => none

def select (row : Send.Row) :=
  match row.ir with
  | .node "seq" "" [.node "call" _ (_::args)] => classify row.method args
  | _ => none

def accepted (row : Send.Row) :=
  Send.check row && NoReturn.safeSite row.ir && row.ty == name && (select row).isSome

-- Dispatch includes the selected overload and the actual arguments, not
-- merely the spelling of the call. Exceptions impose no result obligation.
abbrev Dispatch := String → V → List V → Map → Api → Prop
abbrev Member := Map → V → String → Prop

structure Rails (w : World) (dispatch : Dispatch) (member : Member) where
  -- Normal results are parameter objects. For expect this applies only to
  -- successful single-root hash extraction under standard filter semantics.
  result : ∀ k recv args heap api v post,
    dispatch k recv args heap api → w.send k recv args heap = some (.ok v,post) →
    ∃ id, v = .obj id ∧ member post (.obj id) name

def Resolved (w : World) (dispatch : Dispatch) (row : Send.Row) :=
  ∀ api, select row = some api → ∀ recv args heap v post,
    w.send row.key recv args heap = some (.ok v,post) →
      dispatch row.key recv args heap api

theorem typed (ok : accepted row = true) (rules : Rails w dispatch member)
    (resolved : Resolved w dispatch row)
    (run : Allows w fuel row.ir s (.normal v) post) :
    Send.denotes member row.ty post.heap v := by
  simp only [accepted,Bool.and_eq_true,beq_iff_eq,Option.isSome_iff_exists] at ok
  obtain ⟨⟨⟨check,clean⟩,ty⟩,api,selected⟩ := ok
  apply Send.checkedClean check clean _ run
  intro kind dec _
  rw [ty] at dec
  change some (Send.Kind.instance name) = some kind at dec
  cases dec
  intro recv args heap after result h
  obtain ⟨id,rfl,mem⟩ := rules.result _ _ _ _ _ _ _ (resolved api selected _ _ _ _ _ h) h
  exact mem
#print axioms typed

example : classify "expect" [.node "sym" "id" []] = none := by decide
example : classify "expect" [.node "kwargs" ""
  [.node "sym" "ids" [],.node "array" "" []]] = none := by decide

def audit : IO Unit := do
  let some file ← IO.getEnv "M7_INPUT" | throw (IO.userError "missing term ledger")
  let raw ← IO.FS.readFile file
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Send.Row))
  let kept := rows.filter accepted
  let wb ← IO.getEnv "M7_WB"
  let expected := if wb == some "1" then [9,191,329,932,941] else [106,552,560,564,575,579,598,601,619,634,824,856,880]
  unless kept.map (·.line) == expected do
    throw (IO.userError "Parameters inventory changed")
  for api in [Api.permit,.merge,.expectOne] do
    IO.println ((kept.filter (fun r => select r == some api)).map (·.line))
#eval audit
end Parameters
