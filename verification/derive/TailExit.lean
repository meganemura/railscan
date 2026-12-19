namespace TailExit
inductive Expr where
  | nilLit | zero | emptyHash
  | external (key : String)
  | write (rhs : Expr)
  | branch (yes no : Expr)
  | knownTrue (key : String) (yes no : Expr)

structure Env where
  types : String → List String
  guards : String → Bool

def infer (e : Env) : Expr → List String
  | .nilLit => ["nil"]
  | .zero => ["0"]
  | .emptyHash => ["::Hash[::Integer?, bool]"]
  | .external k => e.types k
  | .write x => infer e x
  | .branch x y => infer e x ++ infer e y
  | .knownTrue k x y => if e.guards k then infer e x else infer e x ++ infer e y

-- Tags describe values, including contextual typing of a fresh empty Hash.
structure World where
  call : String → String → Prop
  test : String → Bool → Prop

inductive Run (w : World) : Expr → String → Prop where
  | nilLit : Run w .nilLit "nil"
  | zero : Run w .zero "0"
  | emptyHash : Run w .emptyHash "::Hash[::Integer?, bool]"
  | external : w.call k t → Run w (.external k) t
  | write : Run w x t → Run w (.write x) t
  | left : Run w x t → Run w (.branch x y) t
  | right : Run w y t → Run w (.branch x y) t
  | yes : w.test k true → Run w x t → Run w (.knownTrue k x y) t
  | no : w.test k false → Run w y t → Run w (.knownTrue k x y) t

theorem sound (e : Env) (w : World)
    (calls : ∀ k t, w.call k t → t ∈ e.types k)
    (guards : ∀ k, w.test k false → e.guards k = false)
    (run : Run w x t) : t ∈ infer e x := by
  induction run with
  | external h => exact calls _ _ h
  | yes _ _ ih => simp only [infer]; split <;> simp [ih]
  | no h _ ih => simp [infer,guards _ h,ih]
  | _ => simp_all [infer]
end TailExit
#print axioms TailExit.sound

theorem TailExit.certify (e : Env) (x : Expr) (bound : List String)
    (ok : (infer e x).eraseDups = bound)
    (w : World) (calls : ∀ k t, w.call k t → t ∈ e.types k)
    (guards : ∀ k, w.test k false → e.guards k = false)
    (t : String) (run : Run w x t) : t ∈ bound := by
  rw [← ok, List.mem_eraseDups]
  exact sound e w calls guards run
#print axioms TailExit.certify
