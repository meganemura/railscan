import Lean.Data.Json

namespace Normalize

-- Public cast admits nil even for a non-null column before persistence.
inductive Value where
  | null
  | str (s : String)
  | other

def text (v : Value) := ∃ s, v = Value.str s

structure Api where
  cast : Value → Value → Prop
  call : String → Value → Value → Prop
  castBound : ∀ a v, cast a v → v = .null ∨ text v
  stringOps : ∀ op a v, op ∈ ["strip","upcase","downcase"] →
    text a → call op a v → text v

inductive Run (api : Api) : List String → Value → Value → Prop where
  | done (a) : Run api [] a a
  | step {op ops a b c} : api.call op a b → Run api ops b c → Run api (op :: ops) a c

def allowed (ops : List String) :=
  ops.all fun op => ["strip","upcase","downcase"].contains op

theorem chain {api ops a b} (run : Run api ops a b)
    (ok : allowed ops = true) (input : text a) : text b := by
  induction run with
  | done => exact input
  | step call _ ih =>
    simp only [allowed,List.all_cons,Bool.and_eq_true,List.contains_iff_mem] at ok
    exact ih ok.2 (api.stringOps _ _ _ ok.1 input call)

theorem callback {api : Api} {raw a b ops} (cast : api.cast raw a)
    (defaultPolicy : a ≠ .null) (ok : allowed ops = true)
    (run : Run api ops a b) : text a ∧ text b := by
  have h := (api.castBound _ _ cast).resolve_left defaultPolicy
  exact ⟨h,chain run ok h⟩

#print axioms callback
end Normalize

open Lean Normalize
def main (args : List String) : IO Unit := do
  let [json] := args | throw (IO.userError "expected operations")
  let ops ← IO.ofExcept (fromJson? (α := List String) (← IO.ofExcept (Json.parse json)))
  IO.println (toJson (allowed ops)).compress
