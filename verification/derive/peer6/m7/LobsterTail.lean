import Lean
open Lean
namespace LobsterTail

inductive Expr where
  | source (key : String)
  | store (rhs : Expr)
  | branch (yes no : Expr)
  deriving FromJson

abbrev Facts := String → Option (List String)

def infer (facts : Facts) : Expr → Option (List String)
  | .source k => facts k
  | .store e => infer facts e
  | .branch l r => do
    let a ← infer facts l
    let b ← infer facts r
    return a ++ b

variable {S V : Type}

structure Effects (S V : Type) where
  read : String → S → V → S → Prop
  write : S → V → V → S → Prop
  test : S → Bool → S → Prop

inductive Run (f : Effects S V) : Expr → S → V → S → Prop where
  | read : f.read k s v t → Run f (.source k) s v t
  | store : Run f e s v m → f.write m v ignored t → Run f (.store e) s v t
  | yes : f.test s true m → Run f a m v t → Run f (.branch a b) s v t
  | no : f.test s false m → Run f b m v t → Run f (.branch a b) s v t

-- Membership must survive tail effects. An arbitrary writer can mutate a Hash.
theorem sound {f : Effects S V} {facts : Facts} {holds : S → V → String → Prop}
    (leaf : ∀ k s v t ts, f.read k s v t → facts k = some ts → ∃ x ∈ ts, holds t v x)
    (stable : ∀ m v w t x, f.write m v w t → holds m v x → holds t v x)
    (run : Run f e s v t) (ok : infer facts e = some ts) :
    ∃ x ∈ ts, holds t v x := by
  induction run generalizing ts with
  | read h => exact leaf _ _ _ _ _ h ok
  | store _ hw ih =>
    obtain ⟨x,h,hx⟩ := ih ok
    exact ⟨x,h,stable _ _ _ _ _ hw hx⟩
  | yes _ _ ih =>
    simp only [infer, Option.bind_eq_bind, Option.bind_eq_some_iff,
      pure, Option.some.injEq] at ok
    obtain ⟨a,ha,b,hb,rfl⟩ := ok
    obtain ⟨x,h,hx⟩ := ih ha
    exact ⟨x,List.mem_append_left _ h,hx⟩
  | no _ _ ih =>
    simp only [infer, Option.bind_eq_bind, Option.bind_eq_some_iff,
      pure, Option.some.injEq] at ok
    obtain ⟨a,ha,b,hb,rfl⟩ := ok
    obtain ⟨x,h,hx⟩ := ih hb
    exact ⟨x,List.mem_append_right _ h,hx⟩
#print axioms sound
end LobsterTail

structure Sample where
  expr : LobsterTail.Expr
  facts : List (String × List String)
  deriving FromJson

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Json.parse raw >>= fromJson? (α := List Sample))
  IO.println (toJson (rows.map fun r =>
    (LobsterTail.infer (fun k => r.facts.lookup k) r.expr).map List.eraseDups)).compress

namespace LobsterTail

def needs : Expr → List String
  | .source k => [k]
  | .store e => needs e
  | .branch a b => needs a ++ needs b

theorem completeDeps (e : Expr) (facts : Facts) :
    (∃ ts, infer facts e = some ts) ↔ ∀ k ∈ needs e, ∃ ts, facts k = some ts := by
  induction e with
  | source k => simp [infer, needs]
  | store e ih => exact ih
  | branch a b ha hb =>
    rw [needs, List.forall_mem_append, ← ha, ← hb]
    cases h : infer facts a <;> cases g : infer facts b <;> simp [infer,h,g]

theorem invalidate (uses : k ∈ needs e) (lost : facts k = none) :
    infer facts e = none := by
  cases h : infer facts e with
  | none => rfl
  | some ts =>
    obtain ⟨xs,hx⟩ := (completeDeps e facts).mp ⟨ts,h⟩ k uses
    rw [lost] at hx
    contradiction

#print axioms invalidate
end LobsterTail
