import More
open Body Terminal
namespace Choice

def branch (c yes no : Expr) := Expr.node "seq" "" [.node "if" "" [c,yes,no]]

theorem selected (guard : Stable c)
    (ok : Allows w fuel (branch c yes no) s (.normal v) post) :
    ∃ n mid b, (eval w n c).run s = (.ok b,mid) ∧
      Allows w n (if truthy b then yes else no) mid (.normal v) post := by
  have h := ok.1
  match fuel with
  | 0 | 1 => cases h
  | n+2 =>
    change outcome ((eval w n c >>= fun b =>
        if truthy b then eval w n yes else eval w n no).run s) = _ at h
    rw [step] at h
    cases eq : (eval w n c).run s with
    | mk result mid =>
      rw [eq] at h
      cases result with
      | error e =>
        cases e <;> cases h
        exact False.elim (guard w n s _ mid eq)
      | ok b =>
        refine ⟨n,mid,b,eq,?_,by simp⟩
        cases ht : truthy b <;> simp only [ht, Bool.false_eq_true,↓reduceIte] at h ⊢ <;> exact h
#print axioms selected

inductive Atom where
  | null | yes | boolean | integer | text | error | grant
  deriving DecidableEq

abbrev Member := Map → V → String → Prop

def holds (member : Member) (heap : Map) (v : V) : Atom → Prop
  | .null => v = .null
  | .yes => v = .bool true
  | .boolean => ∃ b, v = .bool b
  | .integer => ∃ n, v = .num n
  | .text => ∃ t, v = .str t
  | .error => member heap v "::ActiveModel::Error"
  | .grant => member heap v "::Oauth::DeviceGrant"

def decode : String → List Atom
  | "::String | nil" => [.text,.null]
  | "true | nil" => [.yes,.null]
  | "bool?" => [.boolean,.null]
  | "bool" => [.boolean]
  | "::Integer | nil" => [.integer,.null]
  | "::Integer | ::String" => [.integer,.text]
  | "::Integer" => [.integer]
  | "::String" => [.text]
  | "::ActiveModel::Error | nil" => [.error,.null]
  | "::Oauth::DeviceGrant | nil" => [.grant,.null]
  | _ => []

-- These are overload-specific contracts. Evidence that the actual dispatch
-- uses the chosen overload is supplied separately, including app helpers.
def result (k : String) : List Atom :=
  match (k.splitOn ":")[3]? with
  | some "head" | some "request_full_access" => [.yes]
  | some "redirect_to" => [.integer]
  | some "render" | some "reject_code" | some "format_code" => [.text]
  | some "add" => [.error]
  | some "find_by" => [.grant,.null]
  | some "update!" => [.yes,.null]
  | some "update_column" => [.boolean]
  | _ => []

def admits (member : Member) (heap : Map) (v : V) (atoms : List Atom) :=
  ∃ a ∈ atoms, holds member heap v a

def premise (w : World) (member : Member) (e : Expr) :=
  ∀ k r args, e = direct k r args → ∀ recv argv before v after,
    w.send k recv argv before = some (.ok v,after) → admits member after v (result k)

def accepts (atoms : List Atom) : Expr → Bool
  | .node "nil" _ [] => decide (Atom.null ∈ atoms)
  | .node "seq" "" [.node "call" k (r::args)] =>
    extended 128 r && args.all (extended 128) &&
      !(result k).isEmpty && (result k).all (fun a => decide (a ∈ atoms))
  | _ => false

theorem arm (check : accepts atoms e = true) (api : premise w member e)
    (ok : Allows w n e s (.normal v) post) : admits member post.heap v atoms := by
  unfold accepts at check
  split at check
  · have h := ok.1
    cases n with
    | zero => cases h
    | succ n =>
      change (Outcome.normal .null,s) = (Outcome.normal v,post) at h
      cases h
      exact ⟨.null,by simpa using check,rfl⟩
  · simp only [Bool.and_eq_true] at check
    have no := noReturn (w:=w) (s:=s) (extendedSound _ _ check.1.1.1)
      (fun x hx => extendedSound _ _ (List.all_eq_true.mp check.1.1.2 x hx))
    obtain ⟨recv,argv,before,send⟩ := terminal no ok
    obtain ⟨a,ha,h⟩ := api _ _ _ rfl _ _ _ _ _ send
    exact ⟨a,by simpa using List.all_eq_true.mp check.2 a ha,h⟩
  · contradiction

def guardOK : Nat → Expr → Bool
  | 0,_ => false
  | n+1,e => if extended 128 e then true else
    match e with
    | .node "and" _ [l,r] | .node "or" _ [l,r] => guardOK n l && guardOK n r
    | .node "safe_call" _ (r::args) => guardOK n r && args.all (guardOK n)
    | .node "let" _ [x] => guardOK n x
    | _ => false

theorem guardSound (d) : ∀ e, guardOK d e = true → Stable e := by
  induction d with
  | zero => simp [guardOK]
  | succ n ih =>
    intro e ok
    rw [guardOK.eq_def] at ok
    dsimp only at ok
    split at ok
    · exact extendedSound 128 _ (by assumption)
    split at ok
    all_goals try contradiction
    all_goals
      try simp only [Bool.and_eq_true] at ok
      intro w fuel
      cases fuel
      · intro s v post h; cases h
      rw [eval]
    · apply Terminal.bind (ih _ ok.1 w _)
      intro v
      split
      · exact pureClean _
      · exact ih _ ok.2 w _
    · apply Terminal.bind (ih _ ok.1 w _)
      intro v
      split
      · exact pureClean _
      · exact ih _ ok.2 w _
    · apply Terminal.bind (ih _ ok.1 w _)
      rename_i k receiver args notExt f
      intro v
      have callArgs := many w f args (fun x hx => ih x (List.all_eq_true.mp ok.2 x hx))
      cases v <;> first | exact pureClean _ | apply Terminal.bind callArgs
      all_goals
        intro values
        dsimp only
        split
        · apply Terminal.bind (invokeClean _ _ _ _)
          intro ignored
          cases values.getLast? <;> intro st x out h <;> cases h
        · exact invokeClean _ _ _ _
    · apply Terminal.bind (ih _ ok w _)
      intro x s v post h
      cases h

theorem bound (guard : guardOK 32 c = true)
    (y : accepts (decode ty) yes = true) (n : accepts (decode ty) no = true)
    (py : premise w member yes) (pn : premise w member no)
    (ok : Allows w fuel (branch c yes no) s (.normal v) post) :
    admits member post.heap v (decode ty) := by
  obtain ⟨_,_,_,_,run⟩ := selected (guardSound _ _ guard) ok
  split at run
  · exact arm y py run
  · exact arm n pn run
#print axioms bound

structure Entry where
  line : Nat
  expr : Expr
  ty : String
  deriving Lean.FromJson

def test (ty : String) : Expr → Bool
  | .node "seq" "" [.node "if" "" [c,l,r]] =>
    guardOK 32 c && accepts (decode ty) l && accepts (decode ty) r
  | _ => false

theorem checked (h : test ty e = true)
    (dispatch : ∀ c l r, e = branch c l r → premise w member l ∧ premise w member r)
    (ok : Allows w fuel e s (.normal v) post) : admits member post.heap v (decode ty) := by
  unfold test at h
  split at h
  · simp only [Bool.and_eq_true] at h
    obtain ⟨py,pn⟩ := dispatch _ _ _ rfl
    exact bound h.1.1 h.1.2 h.2 py pn ok
  · contradiction
#print axioms checked
-- A return inside the condition bypasses both typed arms.
theorem bypass (w : World) (s : State) :
    Allows w 4 (branch (.node "return" "" [.node "str" "escaped" []])
      (.node "nil" "" []) (.node "nil" "" [])) s (.normal (.str "escaped")) s :=
  ⟨rfl,by simp⟩
#print axioms bypass
end Choice

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let entries ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  let kept := entries.filter (fun r => Choice.test r.ty r.expr)
  for r in kept do
    let .node _ _ [.node _ _ [_,yes,no]] := r.expr | throw (IO.userError "bad shape")
    for bad in [Choice.branch (.node "return" "" [.node "nil" "" []]) yes no,
        Choice.branch (.node "true" "" []) yes (.node "unknown" "" [])] do
      if Choice.test r.ty bad then throw (IO.userError "missing branch or guard")
    if Choice.test "untyped" r.expr then throw (IO.userError "untyped accepted")
  IO.println (Lean.toJson (kept.map (·.line))).compress
