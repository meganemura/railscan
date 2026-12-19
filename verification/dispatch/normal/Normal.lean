-- A conditional result about executions, independent of DB existence.
namespace Finder
inductive Outcome where
  | record (idPresent persisted : Bool)
  | absent
  | raised
  | other
  deriving DecidableEq

def allowed (bang : Bool) : Outcome → Prop
  | .record _ _ => True
  | .raised => True
  | .absent => bang = false
  | .other => False

-- A path includes its nested executions. Unknown dispatch is unconstrained.
inductive Run (bang : Bool) : Bool → Outcome → Prop where
  | hit (id saved : Bool) : Run bang true (.record id saved)
  | miss : Run bang true (if bang then .raised else .absent)
  | error : Run bang true .raised
  | nested {a b : Bool} {x y : Outcome} :
      Run bang a x → Run bang b y → Run bang (a && b) y
  | unknown (x : Outcome) : Run bang false x

theorem sound {bang safe : Bool} {out : Outcome} (run : Run bang safe out) :
    safe = true → allowed bang out := by
  induction run with
  | hit => simp [allowed]
  | miss => cases bang <;> simp [allowed]
  | error => simp [allowed]
  | nested _ _ _ ih => simp only [Bool.and_eq_true]; exact fun h => ih h.2
  | unknown => simp

example : Run true true (.record false false) := .hit false false
example : Run true false .other := .nested (.hit true true) (.unknown .other)
end Finder
