import ParamCore
open Body
namespace Simple

def atom (op arg : String) : Expr := .node "seq" "" [.node op arg []]

theorem literal {w s v post fuel} {op arg : String} {x : V}
    (lit : (op = "true" ∧ arg = "" ∧ x = .bool true) ∨
      (op = "int" ∧ ∃ n, arg.toInt? = some n ∧ x = .num n))
    (out : Allows w fuel (atom op arg) s (.normal v) post) :
    v = x ∧ post = s := by
  have h := out.1
  rcases lit with ⟨rfl,rfl,rfl⟩ | ⟨rfl,n,parse,rfl⟩ <;>
    match fuel with
    | 0 | 1 =>
      change (Outcome.unknown,s) = (Outcome.normal v,post) at h
      cases h
    | f+2 =>
      first
      | change (Outcome.normal (.bool true),s) = (Outcome.normal v,post) at h
        cases h
        exact ⟨rfl,rfl⟩
      | simp [run,eval,atom,parse] at h; change (Outcome.normal (.num n),s) = (Outcome.normal v,post) at h; cases h; exact ⟨rfl,rfl⟩

theorem integer {w s v post fuel arg}
    (out : Allows w fuel (atom "int" arg) s (.normal v) post) :
    (∃ n, v = .num n) ∧ post = s := by
  cases parse : arg.toInt? with
  | some n =>
    have h := literal (x := .num n) (.inr ⟨rfl,n,parse,rfl⟩) out
    exact ⟨⟨n,h.1⟩,h.2⟩
  | none =>
    have h := out.1
    match fuel with
    | 0 | 1 =>
      change (Outcome.unknown,s) = (Outcome.normal v,post) at h
      cases h
    | n+2 => simp [run,eval,atom,parse] at h; change (Outcome.unknown,s) = (Outcome.normal v,post) at h; cases h

theorem delegated {w s v post fuel k}
    (out : Allows w fuel (Param.getter k) s (.normal v) post) :
    w.send k w.self [] s.heap = some (.ok v,post.heap) ∧ post.locals = s.locals := by
  have eq := out.1
  match fuel with
  | 0 | 1 | 2 =>
    change (Outcome.unknown,s) = (Outcome.normal v,post) at eq
    cases eq
  | n+3 =>
    rw [Param.reduction] at eq
    cases h : w.send k w.self [] s.heap with
    | none => simp [h,Param.observe] at eq
    | some p =>
      rcases p with ⟨o,heap⟩
      cases o with
      | error => simp [h,Param.observe] at eq
      | ok x =>
        simp [h,Param.observe] at eq
        obtain ⟨rfl,rfl⟩ := eq
        exact ⟨rfl,rfl⟩
end Simple
namespace Simple
def denotes (sig : String) (v : V) : Prop :=
  (sig = "() -> bool" ∧ ∃ b, v = .bool b) ∨
  (sig = "() -> ::Integer" ∧ ∃ n, v = .num n) ∨
  (sig = "() -> (bool)" ∧ ∃ b, v = .bool b) ∨
  ((sig = "() -> ::String" ∨ sig = "() -> (::String)") ∧ ∃ x, v = .str x) ∨
  (sig = "() -> (::String | nil)" ∧ Param.fits v)

def needs (w : World) (s : State) (c : Param.Certificate) : Prop :=
  ∀ k, Param.site c.ir = some k → ∀ v h,
    w.send k w.self [] s.heap = some (.ok v,h) → denotes c.signature v

def accepts (c : Param.Certificate) : Bool :=
  match c.ir with
  | .node "seq" "" [.node "true" "" []] => c.signature == "() -> bool" && c.key == ""
  | .node "seq" "" [.node "int" _ []] => c.signature == "() -> ::Integer" && c.key == ""
  | _ => Param.site c.ir == some c.key &&
    ["() -> (bool)","() -> ::String","() -> (::String)","() -> (::String | nil)"].contains c.signature

theorem linked {w s v post fuel c} (ok : accepts c = true) (oracle : needs w s c)
    (out : Allows w fuel c.ir s (.normal v) post) :
    denotes c.signature v ∧ post.locals = s.locals := by
  unfold accepts at ok
  split at ok
  · rename_i shape
    rw [shape] at out
    have h := literal (x := .bool true) (.inl ⟨rfl,rfl,rfl⟩) out
    simp at ok
    exact ⟨.inl ⟨ok.1,true,h.1⟩,by rw [h.2]⟩
  · rename_i arg shape
    rw [shape] at out
    have h := integer out
    simp at ok
    exact ⟨.inr (.inl ⟨ok.1,h.1⟩),by rw [h.2]⟩
  · simp at ok
    rw [Param.shape ok.1] at out
    have h := delegated out
    exact ⟨oracle _ ok.1 _ _ h.1,h.2⟩
end Simple
#print axioms Simple.linked
#print axioms Simple.integer
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok rows := Lean.Json.parse raw >>= Lean.fromJson? (α := List Param.Certificate)
    | throw (IO.userError "bad input")
  unless rows.length == 18 && rows.all Simple.accepts do
    throw (IO.userError "mismatch")
  for row in rows do
    if Simple.accepts {row with key := row.key ++ "!"} ||
       Simple.accepts {row with ir := .node "nil" "" []} ||
       Simple.accepts {row with signature := "() -> untyped"} then
      throw (IO.userError "unexpected acceptance")
  IO.println "18 accepted, 54 controls rejected"
