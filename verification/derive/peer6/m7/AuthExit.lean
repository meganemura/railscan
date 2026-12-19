import Std
namespace AuthExit

inductive Field where
  | text (s : String) | yes | lax | other
structure Options where
  value : Field
  httpOnly : Field
  sameSite : Field
  extras : List (String × Field)

def record (o : Options) : Prop :=
  (∃ s, o.value = .text s) ∧ o.httpOnly = .yes ∧ o.sameSite = .lax

-- Post-assignment object, not the return of the Ruby []= method.
def sign (o : Options) (encoded : String) (extra : List (String × Field)) :=
  {o with value := Field.text encoded, extras := extra ++ o.extras}

theorem signed : record (sign ⟨x,.yes,.lax,[]⟩ s extra) :=
  ⟨⟨s,rfl⟩,rfl,rfl⟩

inductive Value where
  | missing | cookie (o : Options) | mode (name : String) | yes | status (n : Int)

def restored : Value → Prop
  | .missing | .mode _ => True
  | .cookie o => record o
  | _ => False

def fallback (x y : Value) :=
  match x with
  | .missing => y
  | _ => x

theorem exits {P : Value → Prop} (hx : restored x) (hy : P y) :
    (restored (fallback x y) ∧ fallback x y ≠ .missing) ∨ P (fallback x y) := by
  cases x <;> simp_all [restored,fallback]

inductive Op where
  | write (url : String) | erase | preserve

def applyOp (v : Option Field) : Op → Option Field
  | .write s => some (.text s)
  | .erase => none
  | .preserve => v

def stored : Option Field → Prop
  | none | some (.text _) => True
  | _ => False

theorem history (ops : List Op) (h : stored v) : stored (ops.foldl applyOp v) := by
  induction ops generalizing v with
  | nil => exact h
  | cons a _ ih =>
    apply ih
    cases a <;> first | exact h | exact trivial

theorem redirect (h : stored v) (root : String) :
    ∃ s, v.getD (.text root) = .text s := by
  cases v with
  | none => exact ⟨root,rfl⟩
  | some f => cases f <;> simp_all [stored]

#print axioms signed
#print axioms exits
#print axioms history
#print axioms redirect
end AuthExit
