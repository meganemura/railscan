-- Semantic premises are over ordinary normal returns, not the Ruby VM.
namespace Normal
variable {V : Type}

-- Model two fields by their current values. Either alias may write.
-- An indexed update must satisfy the domain of the actual destination.
abbrev Fields (V : Type) := Option V × Option V

def accepts (p : V → Prop) (x : Option V) := ∀ v, x = some v → p v

def conforms (p q : V → Prop) (s : Fields V) :=
  accepts p s.1 ∧ accepts q s.2

inductive Write (p q : V → Prop) : Fields V → Fields V → Prop where
  | first {x y z} : accepts p z → Write p q (x,y) (z,y)
  | second {x y z} : accepts q z → Write p q (x,y) (x,z)

inductive Reach (p q : V → Prop) (s : Fields V) : Fields V → Prop where
  | start : Reach p q s s
  | more : Reach p q s t → Write p q t u → Reach p q s u

theorem tuple {p q : V → Prop} {s t}
    (start : conforms p q s) (path : Reach p q s t) :
    conforms p q t := by
  induction path with
  | start => exact start
  | more _ op ih =>
    cases op with
    | first ok => exact ⟨ok,ih.2⟩
    | second ok => exact ⟨ih.1,ok⟩

-- A skipped query and a real query over zero rows need different arms.
inductive Sum (decode : Int → V → Prop) (zero : V) : V → Prop where
  | skipped : Sum decode zero zero
  | queried : decode n v → Sum decode zero v

theorem aggregate {decode : Int → V → Prop} {wrapper : V → Prop} {zero v}
    (codec : ∀ n x, decode n x → wrapper x) (run : Sum decode zero v) :
    wrapper v ∨ v = zero := by
  cases run with
  | skipped => exact .inr rfl
  | queried h => exact .inl (codec _ _ h)

-- Optional polymorphic block. The type A is not fixed to Numeric.
inductive Adjust (call : V → V → Prop) (base : V) : V → Prop where
  | absent : Adjust call base base
  | present : call base v → Adjust call base v

theorem adjusted {num a : V → Prop} {call base v}
    (amount : num base) (block : ∀ x y, num x → call x y → a y)
    (run : Adjust call base v) : num v ∨ a v := by
  cases run with
  | absent => exact .inl amount
  | present h => exact .inr (block _ _ amount h)

-- A successful last assignment returns its RHS. The allocation site
-- ignores this value even if it is nil or the RHS has another class.
def finishInit (receiver : V) (rhs : List V) : V × Option V :=
  (receiver, rhs.getLast?)

theorem lastAssignment {p : V → Prop} (receiver : V) (prior : List V)
    (x : V) (input : p x) :
    (finishInit receiver (prior ++ [x])).1 = receiver ∧
    ∃ v, (finishInit receiver (prior ++ [x])).2 = some v ∧ p v := by
  exact ⟨rfl,x,by simp [finishInit],input⟩

#print axioms tuple
#print axioms aggregate
#print axioms adjusted
#print axioms lastAssignment
end Normal
