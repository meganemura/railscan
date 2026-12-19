-- A fragment ends immediately after the receiver is evaluated. The
-- support relation says a stable local can satisfy every selected guard.
namespace Window
inductive Kind where
  | nil | falsy | truthy
  deriving DecidableEq

def truth (k : Kind) : Bool := decide (k = .truthy)

def allows (path : List Bool) (safe : Bool) (k : Kind) : Bool :=
  path.all (fun b => b == truth k) && (!safe || decide (k ≠ .nil))

def reaches (path : List Bool) (safe : Bool) (k : Kind) : Prop :=
  (∀ b ∈ path, b = truth k) ∧ (safe = true → k ≠ .nil)

theorem valid (path : List Bool) (safe : Bool) (k : Kind) :
    allows path safe k = true ↔ reaches path safe k := by
  cases safe <;> simp [allows, reaches, List.all_eq_true]

-- If an alias can change the local between reads, the same guard
-- sequence imposes no truthiness condition on its final read.
example : (∀ b ∈ [true], b = truth .truthy) ∧
    allows [true] false .falsy = false := by decide
end Window
