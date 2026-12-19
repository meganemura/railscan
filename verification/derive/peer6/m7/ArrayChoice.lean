import Lean.Data.Json
namespace ArrayChoice
inductive Shape where
  | one | many | unknown
  deriving DecidableEq, Lean.FromJson, Lean.ToJson

def choose (sites : List Shape) :=
  if sites.isEmpty then Shape.unknown
  else if sites.all (· == .one) then .one
  else if sites.all (· == .many) then .many else .unknown

variable {V : Type}
inductive Result (V : Type)
  | single (x : Option V)
  | array (xs : List V)

-- Public API over the elements at the selection point.
inductive Normal (xs : List V) : Shape → Result V → Prop
  | empty : xs = [] → Normal xs .one (.single none)
  | hit : x ∈ xs → Normal xs .one (.single (some x))
  | count : (∀ x ∈ ys, x ∈ xs) → Normal xs .many (.array ys)

def admits (ok : V → Prop) (nonempty : Bool) : Shape → Result V → Prop
  | .one, .single none => nonempty = false
  | .one, .single (some x) => ok x
  | .many, .array ys => ∀ x ∈ ys, ok x
  | _, _ => False

theorem selected (mem : actual ∈ sites) (known : choose sites ≠ .unknown) :
    choose sites = actual := by
  unfold choose at *
  by_cases h : sites.isEmpty = true
  · simp [h] at known
  simp only [h] at *
  by_cases g : sites.all (· == Shape.one) = true
  · simp only [g, ite_true]
    exact (eq_of_beq (List.all_eq_true.mp g actual mem)).symm
  simp only [g] at known ⊢
  by_cases k : sites.all (· == Shape.many) = true
  · simp only [k, ite_true]
    exact (eq_of_beq (List.all_eq_true.mp k actual mem)).symm
  · simp only [k] at known
    contradiction


theorem sound {xs : List V} {ok : V → Prop}
    (mem : actual ∈ sites) (known : choose sites ≠ .unknown)
    (elements : ∀ x ∈ xs, ok x) (live : nonempty = true → xs ≠ [])
    (run : Normal xs actual result) : admits ok nonempty (choose sites) result := by
  rw [selected mem known]
  cases run with
  | empty h =>
    cases nonempty with
    | false => rfl
    | true => exact False.elim (live rfl h)
  | hit h => exact elements _ h
  | count subset => exact fun x m => elements x (subset x m)

#print axioms sound
end ArrayChoice

def main (args : List String) : IO Unit := do
  let j ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!))
  let groups : List (List ArrayChoice.Shape) ← IO.ofExcept (Lean.fromJson? j)
  IO.println (Lean.toJson (groups.map ArrayChoice.choose)).compress

namespace ArrayChoice
variable {V S : Type}
-- Effects between selection and the tuple construction may change the
-- chosen list. Only its final element bound is needed.
theorem paginate {xs ys zs : List V} (ok : V → Prop) (flag : Bool)
    (materialized : ∀ x ∈ xs, ok x)
    (run : Normal xs .many (.array ys))
    (frame : (∀ x ∈ ys, ok x) → ∀ x ∈ zs, ok x) :
    ∀ x ∈ (zs,flag).1, ok x := by
  have result := sound (sites := [.many]) (actual := .many) (by simp)
    (by decide) materialized (nonempty := false) (by simp) run
  exact frame result

#print axioms paginate
end ArrayChoice

namespace ArrayChoice
-- Sufficient even under aliasing if all writes into the selected array
-- are accounted for. Reordering, removal and repeated values are allowed.
theorem afterWrites {V : Type} {xs ys zs writes : List V} (ok : V → Prop)
    (materialized : ∀ x ∈ xs, ok x)
    (run : Normal xs .many (.array ys))
    (origin : ∀ x ∈ zs, x ∈ ys ∨ x ∈ writes)
    (typed : ∀ x ∈ writes, ok x) : ∀ x ∈ zs, ok x := by
  apply paginate (zs := zs) ok true materialized run
  intro old x mem
  exact (origin x mem).elim (old x) (typed x)

example : Normal [true] .many (.array [true]) ∧
    ¬ (∀ x ∈ [true,false], x = true) := by
  exact ⟨.count (fun _ m => m), by simp⟩
#print axioms afterWrites
end ArrayChoice
