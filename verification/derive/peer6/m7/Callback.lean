import Std
namespace Callback

inductive Ty where
  | str | opt | int
  deriving DecidableEq

inductive Value where
  | text (s : String)
  | number (i : Int)
  | null

def has : Value → Ty → Prop
  | .text _, .str | .text _, .opt | .null, .opt | .number _, .int => True
  | _, _ => False

def buffer : Option String → Value
  | none => .null
  | some s => .text s

theorem native (b : Option String) (i : Int) :
    has (buffer b) .opt ∧ has (.number i) .int := by
  cases b <;> exact ⟨trivial,trivial⟩

-- One mutable counter map. Interpolation abstracts its contents, never its class.
abbrev State := String → Nat
inductive Expr where
  | arg | interpolate
  | slug (e : Expr)
  | bump (body : Expr)
  | branch (a b : Expr)
  | bind (a b : Expr)

inductive Normal : Expr → Value → State → Value → State → Prop where
  | arg : Normal .arg x s x s
  | interpolate : Normal .interpolate x s (.text t) s
  | slug : Normal e x s (.text a) u → Normal (.slug e) x s (.text b) u
  | bump : Normal e (.text k) (fun j => if j = k then s j + 1 else s j) v u →
      Normal (.bump e) (.text k) s v u
  | left : Normal a x s v u → Normal (.branch a b) x s v u
  | right : Normal b x s v u → Normal (.branch a b) x s v u
  | bind : Normal a x s y t → Normal b y t v u → Normal (.bind a b) x s v u

def infer : Expr → Ty → Option Ty
  | .arg, t => some t
  | .interpolate, _ | .slug _, _ => some .str
  | .bump e, t => if t = .str then infer e .str else none
  | .branch a b, t => if infer a t = infer b t then infer a t else none
  | .bind a b, t => (infer a t).bind (infer b)

theorem sound (h : Normal e x s v u) :
    ∀ {i o}, has x i → infer e i = some o → has v o := by
  induction h with
  | arg => intro i o hx eq; simp [infer] at eq; exact eq ▸ hx
  | interpolate | slug =>
    intro i o _ eq; simp [infer] at eq; subst o; trivial
  | bump _ ih =>
    intro i o _ eq; simp only [infer] at eq; split at eq
    · exact ih (i := .str) trivial eq
    · contradiction
  | left _ ih =>
    intro i o hx eq; simp only [infer] at eq; split at eq
    · exact ih hx eq
    · contradiction
  | right _ ih =>
    intro i o hx eq; simp only [infer] at eq; split at eq
    · rename_i same; exact ih hx (same.symm.trans eq)
    · contradiction
  | @bind a _ _ _ _ b _ _ _ _ ia ib =>
    intro i o hx eq
    cases h₁ : infer a i with
    | none => simp [infer,h₁] at eq
    | some t => exact ib (ia hx h₁) (by simpa [infer,h₁] using eq)

def helper : Expr := .bind (.slug .arg) (.bump (.branch .interpolate .arg))
def header : Expr := .bind helper .interpolate

def name : Ty → String
  | .str => "::String"
  | .opt => "::String?"
  | .int => "::Integer"

def result (e : Expr) := ((infer e .opt).map name).getD "REJECT"
#eval [name .int, result header, name .opt, name .opt, name .opt, name .opt, result helper, name .opt]
example : infer (.branch .arg .interpolate) .opt = none := rfl
#print axioms sound
end Callback
