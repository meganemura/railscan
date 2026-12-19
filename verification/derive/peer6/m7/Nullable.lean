import PrefixCore
import PutCore
open Body Terminal
namespace Nullable

def scalar (v : V) := ∃ s, v = V.str s

-- Nominal membership is explicitly heap independent. The find overload
-- cannot require a scalar id from arbitrary request parameters.
def has (cls : V → String → Prop) (ty : String) (v : V) :=
  v = .null ∨ match ty with
  | "::String?" => scalar v
  | "true | ::String | nil" => v = .bool true ∨ scalar v
  | "::Leaf?" => cls v "::Leaf"
  | "::Edit | ::Array[::Edit] | nil" =>
    cls v "::Edit" ∨ ∃ vs, v = .array vs ∧ ∀ x ∈ vs, cls x "::Edit"
  | _ => False

def targets (k : String) : String :=
  match (k.splitOn ":")[3]? with
  | some "style" | some "metadata_document_host" | some "redirect_destination" => "::String?"
  | some "render_errors" => "true | ::String | nil"
  | some "find_by" => "::Leaf?"
  | some "last" | some "find" => "::Edit | ::Array[::Edit] | nil"
  | _ => ""

def callOK (ty : String) : Expr → Bool
  | .node "call" k (r::args) =>
    ty != "" && targets k == ty && Choice.guardOK 32 r && args.all (Choice.guardOK 32)
  | _ => false

def API (w : World) (cls : V → String → Prop) (x : Expr) :=
  ∀ k r args, x = .node "call" k (r::args) → ∀ recv argv before v after,
    w.send k recv argv before = some (.ok v,after) → has cls (targets k) v

theorem callBound (h : callOK ty x = true) (api : API w cls x)
    (run : Allows w n (.node "seq" "" [x]) s (.normal v) t) : has cls ty v := by
  unfold callOK at h
  split at h
  · rename_i k r args
    simp only [Bool.and_eq_true,beq_iff_eq] at h
    have safe := noReturn (w:=w) (s:=s) (Choice.guardSound _ _ h.1.2)
      (fun x hx => Choice.guardSound _ _ (List.all_eq_true.mp h.2 x hx))
    obtain ⟨rv,av,prior,send⟩ := terminal safe run
    rw [← h.1.1.2]
    exact api k r args rfl rv av prior _ _ send
  · contradiction

def arm (ty : String) : Expr → Bool
  | .node "nil" _ [] => true
  | .node "seq" "" [.node "put" _ [rhs]] => Choice.guardOK 32 rhs && callOK ty rhs
  | .node "seq" "" [rhs] => callOK ty rhs
  | _ => false

def requires (w : World) (cls : V → String → Prop) (e : Expr) :=
  (∀ x, e = .node "seq" "" [x] → API w cls x) ∧
  (∀ f x, e = Store.body f x → API w cls x)

theorem bound (h : arm ty e = true) (calls : requires w cls e)
    (run : Allows w n e s (.normal v) t) : has cls ty v := by
  unfold arm at h
  split at h
  · have eq := run.1
    cases n with
    | zero => cases eq
    | succ =>
      change (Outcome.normal .null,s) = (Outcome.normal v,t) at eq
      cases eq
      exact .inl rfl
  · simp only [Bool.and_eq_true] at h
    obtain ⟨_,_,rhs,_⟩ := Store.evalPut (Choice.guardSound _ _ h.1) run
    exact callBound h.2 (calls.2 _ _ rfl) rhs
  · exact callBound h (calls.1 _ rfl) run
  · contradiction

def test (ty : String) : Expr → Bool
  | .node "seq" "" [.node "if" "" [c,l,r]] =>
    Choice.guardOK 32 c && arm ty l && arm ty r
  | _ => false

theorem checked (ok : test ty e = true)
    (calls : ∀ c l r, e = Choice.branch c l r → requires w cls l ∧ requires w cls r)
    (run : Allows w n e s (.normal v) t) : has cls ty v := by
  unfold test at ok
  split at ok
  · simp only [Bool.and_eq_true] at ok
    obtain ⟨a,b⟩ := calls _ _ _ rfl
    obtain ⟨_,_,_,_,selected⟩ := Choice.selected (Choice.guardSound _ _ ok.1.1) run
    split at selected
    · exact bound ok.1.2 a selected
    · exact bound ok.2 b selected
  · contradiction
#print axioms checked
def sites : Expr → List String
  | .node "seq" "" [.node "call" k _] | .node "seq" "" [.node "put" _ [.node "call" k _]] => [k]
  | _ => []

end Nullable

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Choice.Entry))
  for r in rows do
    let ts := ["::String?","::Leaf?","true | ::String | nil","::Edit | ::Array[::Edit] | nil"]
    if let [ty] := ts.filter fun t => Nullable.test t r.expr then
      let .node "seq" "" [.node "if" "" [_,l,u]] := r.expr | throw (IO.userError "unexpected shape")
      IO.println (Lean.toJson (r.line,ty,Nullable.sites l ++ Nullable.sites u)).compress
