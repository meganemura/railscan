import Lean.Data.Json
namespace GuardExit
structure Witness where
  bareReturns : Nat
  guardUnless : Bool
  protectedOnly : Bool
  declared : Bool
  result : List String
  deriving Lean.FromJson

def check (w : Witness) : Bool :=
  w.declared == !w.protectedOnly &&
    w.result.length == 2 &&
    w.result.contains "nil" && w.result.contains "::ActiveModel::Error"

variable {State : Type}
-- Predicate evaluation includes earlier statements. The taken arm includes
-- any prior effects up to the final call. Exceptions have no normal rule.
inductive Normal (w : Witness) (guard : State → Bool → State → Prop)
    (add : State → String → State → Prop) : State → String → State → Prop where
  | early : i < w.bareReturns → Normal w guard add s "nil" t
  | skip : guard s w.guardUnless t → Normal w guard add s "nil" t
  | take : guard s (!w.guardUnless) u → add u v t → Normal w guard add s v t

theorem sound {w g a s v t} (ok : check w = true)
    (api : ∀ (u : State) (r : String) (z : State), a u r z → r = "::ActiveModel::Error")
    (run : Normal w g a s v t) :
    v ∈ w.result ∧ (w.protectedOnly = true → w.declared = false) := by
  simp [check] at ok
  refine ⟨?_, fun h => by simpa [h] using ok.1.1.1⟩
  cases run with
  | early => exact ok.1.2
  | skip => exact ok.1.2
  | take _ h => rw [api _ _ _ h]; exact ok.2
#print axioms sound
end GuardExit
open Lean GuardExit
def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let .ok ws := Json.parse data >>= fromJson? (α := List Witness)
    | throw (IO.userError "invalid witness")
  IO.println (toJson (ws.map check)).compress
