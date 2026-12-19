import Rename
namespace Flow.Name

-- Small expression language with explicit name observation.
inductive Expr where
  | literal (value : String)
  | argument
  | methodName
  | callee
  | branch (yes no : Expr)

structure Env where
  arg : String
  test : Bool
  definition : String
  selector : String

def eval (e : Env) : Expr → String
  | .literal x => x
  | .argument => e.arg
  | .methodName => e.definition
  | .callee => e.selector
  | .branch a b => if e.test then eval e a else eval e b

-- Some known branch proofs can rule out name-sensitive dead code.
def stable (guard : Option Bool) : Expr → Bool
  | .literal _ | .argument => true
  | .methodName | .callee => false
  | .branch a b =>
    match guard with
    | some true => stable guard a
    | some false => stable guard b
    | none => stable guard a && stable guard b

theorem preserved (x : Expr) (guard : Option Bool) (e : Env)
    (known : guard = none ∨ guard = some e.test) (ok : stable guard x = true)
    (definition selector : String) :
    eval e x = eval { e with definition, selector } x := by
  induction x with
  | literal | argument => rfl
  | methodName | callee => cases ok
  | branch a b ia ib =>
    simp only [eval]
    cases h : e.test <;> simp only [Bool.false_eq_true, ↓reduceIte]
    · rw [h] at ib; apply ib
      rcases known with k | k
      · subst guard; exact (Bool.and_eq_true_iff.mp ok).2
      · rw [h] at k; subst guard; exact ok
    · rw [h] at ia; apply ia
      rcases known with k | k
      · subst guard; exact (Bool.and_eq_true_iff.mp ok).1
      · rw [h] at k; subst guard; exact ok

def observed := Expr.branch .argument .callee
example : stable none observed = false := rfl
example : stable (some true) observed = true := rfl
example : eval ⟨"x",false,"stamp","stamp"⟩ observed ≠
    eval ⟨"x",false,"mark","mark"⟩ observed := by decide +kernel

#print axioms preserved
end Flow.Name

namespace Flow.Name
-- A lookup and return theorem for a call in the recursive fixture.
-- The body environment carries the same flag and argument after editing.
theorem safeStamp {xs t n target src dest} {sites : Fin n → Site}
    (typed : Unique xs t) (edit : Safe target src dest sites)
    (site : Bool → Bool → Fin n)
    (bound : ∀ a, (sites (site a false)).edited = true)
    {a v} (called : Call xs (carry a) v)
    (x : Expr) (guard : Option Bool) (flag : Bool) (arg : String)
    (known : guard = none ∨ guard = some flag) (body : stable guard x = true) :
    old (sites (site a v)) = some target ∧ new dest (sites (site a v)) = some target ∧
    eval ⟨arg,flag,src,src⟩ x = eval ⟨arg,flag,dest,dest⟩ x := by
  obtain ⟨before, after⟩ := stamp typed edit site bound called
  exact ⟨before, after, preserved x guard ⟨arg,flag,src,src⟩ known body dest dest⟩

#print axioms safeStamp
end Flow.Name
