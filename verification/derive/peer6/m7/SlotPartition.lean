import Lean.Data.Json
namespace SlotPartition
inductive Kind where
  | ledger | universal | direct | protectedOnly | withdrawn
  deriving DecidableEq

def credit : Kind → Bool
  | .ledger => true
  | _ => false

def count (k : Kind) (xs : List Kind) := (xs.filter (· == k)).length

theorem concrete (xs : List Kind) :
    (xs.filter credit).length = count .ledger xs := by
  have eq : credit = (· == Kind.ledger) := by funext k; cases k <;> rfl
  rw [eq]; rfl

theorem partition (xs : List Kind) :
    count .ledger xs + count .universal xs + count .direct xs +
    count .protectedOnly xs + count .withdrawn xs = xs.length := by
  induction xs with
  | nil => rfl
  | cons k xs ih =>
    unfold count at *
    cases k <;> simp at * <;> omega

def expected (i : Nat) : Kind :=
  if i == 977 then .withdrawn
  else if [399,426,443].contains i then .universal
  else if i == 786 then .protectedOnly
  else if [554,567,602,825,847,851,976].contains i then .direct
  else .ledger

def label : Kind → String
  | .ledger => "ledger"
  | .universal => "universal"
  | .direct => "direct"
  | .protectedOnly => "protected"
  | .withdrawn => "withdrawn"

def check (rows : List String) := rows == ((List.range 1143).map (label ∘ expected))

theorem exactLabels (ok : check rows = true) :
    rows = ((List.range 1143).map (label ∘ expected)) := eq_of_beq ok

#print axioms partition
#print axioms concrete
#print axioms exactLabels
end SlotPartition

def main (args : List String) : IO Unit := do
  let j ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!))
  let rows ← IO.ofExcept j.getArr?
  let labels ← rows.toList.mapM fun r => IO.ofExcept ((r.getArrVal? 1).bind Lean.Json.getStr?)
  unless SlotPartition.check labels do throw (IO.userError "slot mismatch")
