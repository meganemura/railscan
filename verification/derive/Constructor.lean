-- Normal results of ordinary Class#new. The initialize contract checks
-- inputs only. No dispatch or allocation claim about overridden factories.
namespace Constructor
variable {A V : Type}

structure Api (A V : Type) where
  allowed : A → Prop
  instanceOf : V → Prop
  allocate : V → Prop
  init : V → A → V → Prop
  allocType : ∀ x, allocate x → instanceOf x

def New (p : Api A V) (a : A) (x : V) :=
  p.allocate x ∧ ∃ ignored, p.init x a ignored

def direct (p : Api A V) (t : V → Prop) :=
  ∀ x a b, p.allowed a → p.allocate x → p.init x a b → t b

theorem instanceResult {p : Api A V} {a x} (h : New p a x) : p.instanceOf x :=
  p.allocType x h.1

-- Changing the direct result while preserving normal completion
-- does not change the constructor relation on accepted arguments.
theorem erase {p q : Api A V} (alloc : p.allocate = q.allocate)
    (completion : ∀ x a, p.allowed a → p.allocate x →
      ((∃ b, p.init x a b) ↔ (∃ b, q.init x a b)))
    {a} (ha : p.allowed a) (x : V) : New p a x ↔ New q a x := by
  unfold New
  rw [← alloc]
  exact and_congr_right fun hx => completion x a ha hx

def sample (b : Bool) : Api Unit Bool where
  allowed := fun _ => True
  allocate := fun x => x = true
  instanceOf := fun x => x = true
  init := fun _ _ v => v = b
  allocType := fun _ h => h

theorem indistinguishable :
    (∀ a x, New (sample true) a x ↔ New (sample false) a x) ∧
    direct (sample true) (· = true) ∧ ¬direct (sample false) (· = true) := by
  simp [New,sample,direct]

#print axioms instanceResult
#print axioms erase
#print axioms indistinguishable
end Constructor
