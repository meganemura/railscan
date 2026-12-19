-- An ordinary return can read the stack only after a string-producing
-- instruction. A jump resumes at a label with arbitrary stack contents.
namespace Sigfactory.StringExits

inductive Op where
  | make | other | label | leave
  deriving DecidableEq

def safe : Bool → List Op → Bool
  | _, [] => true
  | ready, op :: tail =>
    (op != .leave || ready) && safe (op == .make) tail

def check (code : List Op) : Bool :=
  code.contains .leave && safe false code

-- The Boolean describes the current top, not a prediction by the checker.
-- The abstract machine permits arbitrary fallthrough results except
-- after make, and even permits jumps to unreachable labels.
inductive Arrive (code : List Op) : List Op → Bool → Prop where
  | start : Arrive code code value
  | jump (target : code = pre ++ .label :: rest) : Arrive code (.label :: rest) value
  | step (prior : Arrive code (op :: rest) old) (runs : op ≠ .leave)
      (makes : op = .make → value = true) : Arrive code rest value

private theorem parts {a b : Bool} (h : (a && b) = true) : a = true ∧ b = true := by
  cases a <;> cases b <;> first | exact ⟨rfl, rfl⟩ | contradiction

private theorem tailSafe {op : Op} {rest : List Op} {b : Bool}
    (h : safe b (op :: rest) = true) : safe (op == .make) rest = true :=
  (parts (a := op != .leave || b) (b := safe (op == .make) rest) h).2

private theorem suffix {code : List Op} {ready : Bool}
    (h : safe ready code = true) (pre rest : List Op) (eq : code = pre ++ rest) :
    ∃ bit, safe bit rest = true := by
  subst code
  induction pre generalizing ready with
  | nil => exact ⟨ready, h⟩
  | cons op tail ih =>
    exact ih (tailSafe (op := op) (rest := tail ++ rest) (b := ready) h)

theorem sound {code rest : List Op} {value : Bool}
    (pass : check code = true) (run : Arrive code (.leave :: rest) value) :
    value = true := by
  have start := (parts (a := code.contains .leave) (b := safe false code) pass).2
  have inv : ∀ {pc v}, Arrive code pc v → ∃ b, safe b pc = true ∧ (b = true → v = true) := by
    intro pc v reach
    induction reach with
    | start => exact ⟨false, start, by intro h; contradiction⟩
    | jump eq =>
      obtain ⟨b, hb⟩ := suffix start _ _ eq
      exact ⟨false, hb, by intro h; contradiction⟩
    | step _ _ makes ih =>
      obtain ⟨b, hb, _⟩ := ih
      exact ⟨_, tailSafe hb, fun eq => makes (of_decide_eq_true eq)⟩
  obtain ⟨b, hb, implies⟩ := inv run
  exact implies (parts (a := b) (b := safe false rest) hb).1

example : check [.make, .label, .leave] = false := by decide
example : check [.make, .leave, .other, .leave] = false := by decide
example : check [.make, .leave] = true := by decide
end Sigfactory.StringExits
