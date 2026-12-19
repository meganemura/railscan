namespace NormalUnion
variable {V : Type}
inductive Evidence (V : Type) where
  | dead
  | known (p : V → Prop)
  | unknown

def covers (e : Evidence V) (v : V) : Prop :=
  match e with
  | .dead => False
  | .known p => p v
  | .unknown => True

def join : Evidence V → Evidence V → Evidence V
  | .dead,e => e
  | e,.dead => e
  | .known p,.known q => .known (fun x => p x ∨ q x)
  | _,_ => .unknown

theorem union (a b : Evidence V) (v : V) :
    covers (join a b) v ↔ covers a v ∨ covers b v := by
  cases a <;> cases b <;> simp [join,covers]

def restrict (e : Evidence V) (truth : V → Bool) : Evidence V :=
  match e with
  | .known p => .known (fun x => p x ∧ truth x = true)
  | e => e

inductive Exit (truth : V → Bool) (left : V → Prop) (rhs : V → V → Prop) : V → Prop where
  | keep : left x → truth x = true → Exit truth left rhs x
  | assign : left x → truth x = false → rhs x v → Exit truth left rhs v

variable {truth : V → Bool} {left : V → Prop} {rhs : V → V → Prop}

theorem sound (lhs : ∀ x, left x → covers a x)
    (right : ∀ x, left x → truth x = false → ∀ v, rhs x v → covers b v)
    (out : Exit truth left rhs v) :
    covers (join (restrict a truth) b) v := by
  apply (union ..).mpr
  cases out with
  | keep l t =>
    left
    have h := lhs _ l
    cases a <;> simp_all [restrict,covers]
  | assign l f r => exact .inr (right _ l f _ r)

theorem discardCriterion (p : V → Prop)
    (kept : ∀ x, left x → truth x = true → p x) :
    (∀ v, Exit truth left rhs v → p v) ↔
      (∀ x, left x → truth x = false → ∀ v, rhs x v → p v) := by
  constructor
  · exact fun h _ l f _ r => h _ (.assign l f r)
  · intro h v run
    cases run with
    | keep l t => exact kept _ l t
    | assign l f r => exact h _ l f _ r

theorem arbitraryRight (p : V → Prop) (l : left x) (f : truth x = false)
    (claim : ∀ rhs : V → V → Prop, ∀ v, Exit truth left rhs v → p v) :
    ∀ v, p v := fun v => claim (fun _ _ => True) v (.assign l f trivial)

theorem noReturn (blocked : ∀ x, left x → truth x = false → ∀ v, ¬rhs x v)
    (lhs : ∀ x, left x → covers a x) (run : Exit truth left rhs v) :
    covers (restrict a truth) v := by
  have h := sound (b := .dead) lhs (fun x l f v => blocked x l f v) run
  exact ((union ..).mp h).resolve_right (fun h => h)

#print axioms sound
#print axioms discardCriterion
#print axioms arbitraryRight
#print axioms noReturn
end NormalUnion

namespace NormalUnion
variable {S V : Type}
structure Loop (S V : Type) where
  stop : S → Prop
  step : S → S → Prop
  leave : S → V → Prop
  nil : V

inductive Reach (l : Loop S V) (start : S) : S → Prop where
  | init : Reach l start start
  | next : Reach l start s → l.step s t → Reach l start t

inductive Result (l : Loop S V) (start : S) : V → Prop where
  | done : Reach l start s → l.stop s → Result l start l.nil
  | brk : Reach l start s → l.leave s v → Result l start v

theorem loopCriterion (l : Loop S V) (p : V → Prop) :
    (∀ v, Result l start v → p v) ↔
    (∀ s, Reach l start s → l.stop s → p l.nil) ∧
    (∀ s, Reach l start s → ∀ v, l.leave s v → p v) := by
  constructor
  · exact fun h => ⟨fun _ r t => h _ (.done r t),fun _ r _ b => h _ (.brk r b)⟩
  · intro h v r
    cases r with
    | done path done => exact h.1 _ path done
    | brk path b => exact h.2 _ path _ b

theorem loopBound (l : Loop S V) (inv : S → Prop)
    (base : inv start) (step : ∀ s t, inv s → l.step s t → inv t)
    (normal : ∀ s, inv s → l.stop s → covers a l.nil)
    (breaks : ∀ s, inv s → ∀ v, l.leave s v → covers b v)
    (out : Result l start v) : covers (join a b) v := by
  have reach : ∀ s, Reach l start s → inv s := by
    intro s path
    induction path with
    | init => exact base
    | next _ st ih => exact step _ _ ih st
  apply (union ..).mpr
  cases out with
  | done path done => exact .inl (normal _ (reach _ path) done)
  | brk path br => exact .inr (breaks _ (reach _ path) _ br)

#print axioms loopCriterion
#print axioms loopBound
end NormalUnion
