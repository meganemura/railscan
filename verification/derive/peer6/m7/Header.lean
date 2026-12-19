import TextCore
open Body
namespace Header

def text (v : V) := ∃ s, v = V.str s
def maybe (v : V) := v = .null ∨ text v
def boolean (v : V) := ∃ b, v = V.bool b

-- Key-specific bridge into the current environment. No global type for get_header.
def Reads (w : World) (site key : String) (s : State) (env : Map) :=
  ∀ v h, w.send site w.self [.str key] s.heap = some (.ok v,h) →
    v = read env key

theorem lookup {P : V → Prop} (edge : Reads w site key s env)
    (input : P (read env key))
    (ok : Allows w n (.node "literal" site [.node "str" key []]) s (.normal v) t) :
    P v := by
  have h := ok.1
  cases n with
  | zero => cases h
  | succ n =>
    have reduce : (eval w (n+1) (.node "literal" site [.node "str" key []])).run s =
        (finish (w.send site w.self [.str key] s.heap)).run s := by rw [eval]; rfl
    unfold run at h
    rw [reduce] at h
    cases eq : w.send site w.self [.str key] s.heap with
    | none => rw [eq] at h; cases h
    | some r =>
      obtain ⟨a,h'⟩ := r
      rw [eq] at h
      cases a with
      | error e => cases h
      | ok x =>
        have he := edge x h' eq
        cases h
        rw [he]
        exact input
#print axioms lookup

-- Sequencing after the actual return state. The first edge can establish
-- dispatch facts in the post-heap instead of assuming a pure accessor.
theorem verb {valid : State → Prop}
    (edge : Reads w site key s env)
    (input : text (read env key))
    (frame : ∀ v t, Allows w n (.node "literal" site [.node "str" key []]) s (.normal v) t → valid t)
    (eqRule : ∀ x t y h, valid t →
      w.send cmp (.str x) [.str constant] t.heap = some (.ok y,h) → boolean y)
    (first : Allows w n (.node "literal" site [.node "str" key []]) s (.normal v) mid)
    (second : w.send cmp v [.str constant] mid.heap = some (.ok y,h)) : boolean y := by
  obtain ⟨x,rfl⟩ := lookup edge input first
  exact eqRule x mid y h (frame _ _ first) second

theorem absent : maybe (read [] "HTTP_USER_AGENT") ∧ ¬ text (read [] "HTTP_USER_AGENT") := by
  exact ⟨Or.inl rfl, fun ⟨_,he⟩ => by cases he⟩
#print axioms verb
end Header

namespace Header
structure Evidence where
  rule : String
  key : String
  ty : String
  deriving Lean.FromJson

def infer (r : Evidence) : Option String :=
  match r.rule,r.key with
  | "lookup","REQUEST_METHOD" | "interp","" => some "::String"
  | "lookup","HTTP_USER_AGENT" | "lookup","HTTP_REFERER" => some "::String?"
  | "verb","REQUEST_METHOD" => some "bool"
  | _,_ => none

def accepts (r : Evidence) := infer r == some r.ty

def contains (ty : String) (v : V) :=
  (ty = "::String" ∧ text v) ∨ (ty = "::String?" ∧ maybe v) ∨ (ty = "bool" ∧ boolean v)

theorem narrow (checked : accepts r = true) (result : infer r = some ty)
    (ok : contains ty v) : contains r.ty v := by
  simp [accepts,result] at checked
  exact checked ▸ ok
theorem output (checked : accepts r = true)
    (runRule : match r.rule,r.key with
      | "lookup","REQUEST_METHOD" | "interp","" => text v
      | "lookup","HTTP_USER_AGENT" | "lookup","HTTP_REFERER" => maybe v
      | "verb","REQUEST_METHOD" => boolean v
      | _,_ => False) : contains r.ty v := by
  unfold accepts infer at checked
  split at checked <;> simp at checked
  all_goals simp_all [contains]
#print axioms output
end Header

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Header.Evidence))
  unless rows.all Header.accepts do throw (IO.userError "unexpected return")
  IO.println rows.length
