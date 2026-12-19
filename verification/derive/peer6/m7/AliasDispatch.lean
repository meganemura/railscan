import Lean.Data.Json
namespace AliasDispatch

-- IDs stand for class/module objects, not constant spellings.
abbrev Env := String → Option String
abbrev Actual := String → String
def represents (e : Env) (a : Actual) :=
  ∀ k id, e k = some id → a k = id

inductive Op where
  | copy (dst src : String)
  | forget (dst : String)
  | edit (receiver : String) (name : Option String)
  deriving Lean.FromJson

structure Dep where
  id : String
  name : String
  deriving Lean.FromJson, DecidableEq

def bind (s : String → α) (k : String) (v : α) := fun j => if j = k then v else s j

def advance (e : Env) : Op → Env
  | .copy d s => bind e d (e s)
  | .forget d => bind e d none
  | .edit .. => e

def possible (known : Option String) (x : String) : Bool :=
  match known with
  | none => true
  | some y => y == x

def touches (e : Env) (d : Dep) : Op → Bool
  | .edit r n => possible (e r) d.id && possible n d.name
  | _ => false

def clean (e : Env) (d : Dep) : List Op → Bool
  | [] => true
  | o :: os => !touches e d o && clean (advance e o) d os

-- A token represents the entire effective dispatch observation at a
-- host and name, including super, visibility and body identity.
abbrev World := Dep → Nat

inductive Step : Actual → World → Op → Actual → World → Prop where
  | copy : Step a w (.copy d s) (bind a d (a s)) w
  | forget : Step a w (.forget d) (bind a d arbitraryID) w
  | edit (frame : ∀ d, d.id ≠ a receiver ∨ possible name d.name = false → w d = v d) :
      Step a w (.edit receiver name) a v

inductive Steps : Actual → World → List Op → Actual → World → Prop where
  | nil : Steps a w [] a w
  | cons : Step a w op mid u → Steps mid u ops last z → Steps a w (op::ops) last z

theorem environment (h : represents e a) (s : Step a w op a' v) :
    represents (advance e op) a' := by
  cases s with
  | copy =>
    intro k id eq
    simp only [advance,bind] at *
    split at eq <;> simp_all [represents]
  | forget =>
    intro k id eq
    simp only [advance,bind] at *
    split at eq <;> simp_all [represents]
  | edit => exact h

theorem one (h : represents e a) (s : Step a w op a' v)
    (ok : touches e d op = false) : w d = v d := by
  cases s with
  | copy | forget => rfl
  | @edit name _ _ receiver frame =>
    apply frame
    by_cases hd : d.id = a receiver
    · right
      have p : possible (e receiver) d.id = true := by
        cases hr : e receiver with
        | none => rfl
        | some val => simp [possible,hd,h _ _ hr]
      simpa [touches,p] using ok
    · exact Or.inl hd

theorem stable (h : represents e a) (run : Steps a w ops a' v)
    (ok : clean e d ops = true) : w d = v d := by
  induction run generalizing e with
  | nil => rfl
  | cons head _ ih =>
    simp only [clean,Bool.and_eq_true,Bool.not_eq_true'] at ok
    exact (one h head ok.1).trans (ih (environment h head) ok.2)

def finish (e : Env) (ops : List Op) := ops.foldl advance e

theorem finalEnv (h : represents e a) (run : Steps a w ops a' v) :
    represents (finish e ops) a' := by
  induction run generalizing e with
  | nil => exact h
  | cons head _ ih => exact ih (environment h head)

-- A checked dispatch on a named class additionally needs the class
-- constant to resolve to the same object at observation time.
def retains (e : Env) (ops : List Op) (d : Dep) :=
  e d.id == some d.id && finish e ops d.id == some d.id && clean e d ops

theorem retained (h : represents e a) (run : Steps a w ops a' v)
    (ok : retains e ops d = true) :
    a d.id = d.id ∧ a' d.id = d.id ∧ w d = v d := by
  simp only [retains,Bool.and_eq_true,beq_iff_eq] at ok
  exact ⟨h _ _ ok.1.1, finalEnv h run _ _ ok.1.2, stable h run ok.2⟩

example : !retains some [.copy "Other" "Book", .edit "Other" (some "save")]
    ⟨"Book","save"⟩ := by decide
example : retains some [.copy "Other" "Book", .copy "Other" "Page",
    .edit "Other" (some "save")] ⟨"Book","save"⟩ := by decide
example : !retains some [.copy "Book" "Page"] ⟨"Book","save"⟩ := by decide

#print axioms retained
end AliasDispatch
