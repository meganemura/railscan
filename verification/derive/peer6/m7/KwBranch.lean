import Lean.Data.Json
namespace KwBranch

structure Row where
  owner : String
  name : String
  calls : List (List String)
  prior : String
  decoded : List String
  deriving Lean.FromJson

def strip (s : String) :=
  (s.replace ", **untyped options)" ")").replace ", **untyped)" ")"

def positional (args : List String) :=
  args == (List.range args.length).map toString

def check (r : Row) :=
  !r.calls.isEmpty && r.calls.all positional && strip r.prior != r.prior &&
  r.decoded == [strip r.prior,r.prior]

theorem included (h : check r = true) :
    r.prior ∈ r.decoded ∧ ∀ a ∈ r.calls, positional a = true := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at h
  exact ⟨by simp [h.2], List.all_eq_true.mp h.1.1.2⟩

-- Non-rest arguments, block and receiver use the same admission predicate.
-- The specialized branch adds only an empty residual keyword constraint.
def selectBranch (prior : α → Prop) (extra : α → List β) (x : α) :=
  (prior x ∧ extra x = []) ∨ prior x

theorem domain : selectBranch prior extra x ↔ prior x :=
  ⟨fun h => h.elim And.left id, Or.inr⟩

theorem normal {prior : α → Prop} {run : α → γ → Prop} {allowed : γ → Prop} (contract : ∀ y, prior y → run y v → allowed v)
    (admit : selectBranch prior extra x) (exec : run x v) : allowed v :=
  contract x (domain.mp admit) exec

#print axioms included
#print axioms normal
end KwBranch

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List KwBranch.Row))
  unless rows.length == 84 && rows.all KwBranch.check do throw (IO.userError "projection")
  for r in rows do
    for bad in [{r with calls := ["unexpected"] :: r.calls},
                {r with decoded := r.decoded.take 1}, {r with decoded := r.decoded.reverse}] do
      if KwBranch.check bad then throw (IO.userError "negative")
  IO.println "84 branch pairs, 252 rejected controls"
