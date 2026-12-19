import Lean.Data.Json
namespace VoteReason

inductive Value where
  | text (s : String)
  | absent
  | other

inductive Change where
  | keep | string | clear | unknown
  deriving Lean.FromJson

inductive Effect : Change → Value → Value → Prop
  | keep : Effect .keep v v
  | string : Effect .string old (.text s)
  | clear : Effect .clear old .absent
  | unknown : Effect .unknown old v

inductive Run : List Change → Value → Value → Prop
  | done : Run [] v v
  | step : Effect op v w → Run rest w u → Run (op::rest) v u

def accepts : Value → Bool
  | .other => false
  | _ => true

def update (b : Bool) : Change → Bool
  | .keep => b
  | .clear | .string => true
  | .unknown => false

theorem safe (run : Run xs v u) (prior : b = true → accepts v = true)
    (ok : xs.foldl update b = true) : accepts u = true := by
  induction run generalizing b with
  | done => exact prior ok
  | @step op _ _ rest _ e _ ih =>
    refine ih (b := update b op) ?_ ok
    cases e <;> simp [update,accepts]
    exact prior

-- Standard String-keyed Hash lookup succeeds only on an actual key.
inductive Checked (keys : List String) : Value → Prop
  | pass : k ∈ keys → Checked keys (.text k)

theorem checked (key : Checked keys v) (run : Run xs v u)
    (ok : xs.foldl update true = true) : accepts u = true := by
  exact safe run (by cases key; intro; rfl) ok


theorem failed (xs : List Change) (v : Value) (b : Bool)
    (lost : xs.foldl update b = false) (pre : b = false → v = .other) :
    Run xs v .other := by
  induction xs generalizing v b with
  | nil => rw [pre lost]; exact .done
  | cons op xs ih =>
    cases op with
    | keep => exact .step .keep (ih v b lost pre)
    | clear => exact .step .clear (ih _ true lost (by simp))
    | string => exact .step (.string (s := "S")) (ih _ true lost (by simp))
    | unknown => exact .step .unknown (ih .other false lost (by simp))

#print axioms checked
#print axioms failed
end VoteReason

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List (List VoteReason.Change)))
  IO.println (Lean.toJson (rows.map fun xs => xs.foldl VoteReason.update true)).compress
