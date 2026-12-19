namespace CacheResults
-- Values after callbacks. A nested array survives flatten!(1).
inductive Value where
  | nil | no | views | obj (id : Nat) | array (xs : List Value)
  deriving Inhabited

def truth : Value → Bool
  | .nil | .no => false
  | _ => true

def present : Value → Bool
  | .nil => false
  | _ => true

def dependencies (callbacks : List Value) := Value.array (callbacks.filter truth)

-- The head array contributes its members, the tail contributes the
-- result of one Array conversion, or a singleton for a scalar.
def fragment (env : Value) (head tail : List Value) :=
  Value.array ((Value.views :: env :: (head ++ tail)).filter present)

def arrayOf (p : Value → Prop) : Value → Prop
  | .array xs => ∀ x ∈ xs, p x
  | _ => False

theorem deps (xs : List Value) :
    arrayOf (fun x => x ≠ .nil ∧ x ≠ .no) (dependencies xs) := by
  intro x mem
  have h := (List.mem_filter.mp mem).2
  cases x <;> simp_all [truth]

theorem keys (env : Value) (head tail : List Value) :
    arrayOf (· ≠ .nil) (fragment env head tail) ∧
    ∃ rest, fragment env head tail = .array (.views :: rest) := by
  constructor
  · intro x mem
    have h := (List.mem_filter.mp mem).2
    rintro rfl
    simp [present] at h
  · simp [fragment, List.filter, present]

example : fragment .nil [] [.no, .array [.nil]] =
    .array [.views, .no, .array [.nil]] := by rfl

end CacheResults
