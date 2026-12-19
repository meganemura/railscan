import Text
open Body Terminal
namespace Store

def body (field : String) (rhs : Expr) :=
  Expr.node "seq" "" [.node "put" field [rhs]]

def assign (s : State) (field : String) (v : V) :=
  { s with heap := write s.heap field v }

theorem evalPut (hr : Stable rhs)
    (normal : Allows w fuel (body field rhs) s (.normal v) post) :
    ∃ n mid, Allows w n (.node "seq" "" [rhs]) s (.normal v) mid ∧
      post = assign mid field v := by
  have stable : Stable (body field rhs) := by
    intro world n
    match n with
    | 0 | 1 => intro st val out h; cases h
    | n+2 =>
      apply Terminal.bind (hr world n) (k:=fun x => do
        modify fun st => {st with heap := write st.heap field x}
        pure x)
      intro x st val out h
      cases h
  have h := TextExit.normalValue stable normal
  match fuel with
  | 0 | 1 => cases h
  | n+2 =>
    change ((eval w n rhs >>= fun x => do
      modify fun st => {st with heap := write st.heap field x}
      pure x) : M V).run s = _ at h
    rw [Terminal.step] at h
    cases eq : (eval w n rhs).run s with
    | mk result mid =>
      rw [eq] at h
      cases result with
      | error => cases h
      | ok x =>
        change (Except.ok x,assign mid field x) = (Except.ok v,post) at h
        cases h
        refine ⟨n+1,mid,⟨?_,by simp⟩,rfl⟩
        unfold Body.run
        have seq : (eval w (n+1) (.node "seq" "" [rhs])).run s = (.ok v,mid) := eq
        rw [seq]
#print axioms evalPut

abbrev Member := Map → V → String → Prop
inductive Output where
  | nominal (name : String)
  | nullable (name : String)
  | both (model api : String)

def decode (ty : String) : Option Output :=
  match ty.splitOn " | " with
  | [c,"nil"] => if ["::Account","::ModMail","::Oauth::DeviceGrant"].contains c then
      some (.nullable c) else none
  | [t] =>
    match t.splitOn " & " with
    | [c,i] => if ["::User","::Book","::Domain","::Origin","::ModMail"].contains c &&
        i == c ++ "::_Unsaved" then some (.both c i) else none
    | [c] => if ["::Book","::User","::Leaf","::Oauth::Client","::ActiveSupport::StringInquirer",
        "::ActiveRecord::Relation","::User::ActiveRecord_Relation",
        "::ModMail::ActiveRecord_Relation"].contains c then some (.nominal c) else none
    | _ => none
  | _ => none

def fits (member : Member) (h : Map) (v : V) : Output → Prop
  | .nominal c => member h v c
  | .nullable c => v = .null ∨ member h v c
  | .both c i => member h v c ∧ member h v i

def frame (member : Member) (field : String) :=
  ∀ h v c, member h v c → member (write h field v) v c

theorem preserve (f : frame member field) (before : fits member h v ty) :
    fits member (write h field v) v ty := by
  cases ty with
  | nominal => exact f _ _ _ before
  | nullable => exact Or.imp_right (f _ _ _) before
  | both => exact ⟨f _ _ _ before.1,f _ _ _ before.2⟩

-- Membership could depend on the overwritten field.
example : ¬ frame (fun h _ _ => read h "@flag" = .null) "@flag" := by
  intro h
  have bad : read (write [] "@flag" (.num 1)) "@flag" = .null :=
    h [] (.num 1) "T" rfl
  cases bad

def contract (w : World) (member : Member) (k : String) (ty : Output) :=
  ∀ recv argv before after v, w.send k recv argv before = some (.ok v,after) →
    fits member after v ty

def supported (k : String) (r : Expr) (args : List Expr) :=
  extended 128 r && args.all (extended 128) &&
    ["account","find","inquiry","positioned","new","ordered","find_pending_by_user_code",
      "active","find_or_initialize_by","all","find_by"].contains ((k.splitOn ":")[3]?.getD "")

theorem typed (ok : supported k r args = true)
    (api : contract w member k ty) (stable : frame member field)
    (normal : Allows w fuel (body field (.node "call" k (r::args))) s (.normal v) post) :
    fits member post.heap v ty ∧ read post.heap field = v := by
  simp only [supported,Bool.and_eq_true] at ok
  have hr := extendedSound _ _ ok.1.1
  have ha : ∀ x ∈ args, Stable x :=
    fun x hx => extendedSound _ _ (List.all_eq_true.mp ok.1.2 x hx)
  obtain ⟨n,mid,done,rfl⟩ := evalPut (callStable k r args hr ha) normal
  obtain ⟨recv,argv,before,h⟩ := terminal (noReturn hr ha) done
  refine ⟨preserve stable (api _ _ _ _ _ h),?_⟩
  simp [assign,Body.read,Body.write]
#print axioms typed

def shape : Expr → Bool
  | .node "seq" "" [.node "put" _ [.node "call" k (r::args)]] => supported k r args
  | _ => false

theorem checked (ok : shape e = true) (decoded : decode text = some ty)
    (premise : ∀ field k r args, e = body field (.node "call" k (r::args)) →
      contract w member k ty ∧ frame member field)
    (normal : Allows w fuel e s (.normal v) post) :
    (∃ out, decode text = some out ∧ fits member post.heap v out) ∧
      ∃ field, read post.heap field = v := by
  unfold shape at ok
  split at ok
  · obtain ⟨api,stable⟩ := premise _ _ _ _ rfl
    obtain ⟨val,stored⟩ := typed ok api stable normal
    exact ⟨⟨ty,decoded,val⟩,_,stored⟩
  · contradiction
#print axioms checked

def audit (path : String) : IO Unit := do
  let raw ← IO.FS.readFile path
  let entries ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List TextExit.Entry))
  let kept := entries.filter fun r => (decode r.ty).isSome && shape r.expr
  IO.println (Lean.toJson (kept.map (·.line))).compress

def testInput : IO Unit := do
  let some path ← IO.getEnv "STORE_INPUT" | throw (IO.userError "STORE_INPUT missing")
  audit path
#eval testInput
end Store

namespace Store
theorem distinctRead (h : Map) (other field : String) (v : V) (ne : other ≠ field) :
    Body.read (write h field v) other = Body.read h other := by
  unfold Body.read write
  have beq : (other == field) = false := by simp [ne]
  have e : (h.filter (·.1 != field)).lookup other = h.lookup other := by
    induction h with
    | nil => rfl
    | cons a h ih =>
      obtain ⟨key,value⟩ := a
      by_cases eq : key = field
      · subst key; simp [List.lookup,ih,beq]
      · simp [List.lookup,eq,ih]
  simp [List.lookup,beq,e]

-- A semantic dependency assertion is still needed. Disjointness alone
-- cannot establish that the supplied read set is complete.
def depends (member : Member) (keys : List String) :=
  ∀ h h' v c, (∀ key ∈ keys, Body.read h key = Body.read h' key) →
    member h v c → member h' v c

theorem frameOfReads (support : depends member keys) (apart : field ∉ keys) :
    frame member field := by
  intro h v c before
  apply support _ _ _ _ _ before
  intro key inside
  exact (distinctRead h key field v (fun eq => apart (eq ▸ inside))).symm

theorem nominalFrame (cls : V → String → Prop) (f : String) :
    frame (fun _ v c => cls v c) f := fun _ _ _ h => h

#print axioms frameOfReads
end Store
