import Lean.Data.Json
namespace ReaderPhase

-- The same field of the same receiver throughout a trace.
-- P describes the non-nil part of the declared reader return.
inductive Event (V : Type) where
  | write (v : Option V)
  | expose
  | clear

def fits (p : V → Prop) (nullable : Bool) : Option V → Prop
  | none => nullable = true
  | some v => p v

def safe (p : V → Prop) (nullable : Bool) (cell : Option V) : List (Event V) → Prop
  | [] => fits p nullable cell
  | .write v :: es => safe p nullable v es
  | .clear :: es => safe p nullable none es
  | .expose :: es => fits p nullable cell ∧ safe p nullable cell es

-- A bit tracks possible absence, including nil assignments. Each writer
-- must independently establish membership for any non-nil value.
def check (nullable absent : Bool) : List (Event V) → Bool
  | [] => !absent || nullable
  | .write v :: es => check nullable v.isNone es
  | .clear :: es => check nullable true es
  | .expose :: es => (!absent || nullable) && check nullable absent es

theorem sound {p : V → Prop} {es : List (Event V)} {cell : Option V}
    (first : fits p true cell)
    (writers : ∀ v, Event.write (some v) ∈ es → p v)
    (ok : check nullable cell.isNone es = true) : safe p nullable cell es := by
  induction es generalizing cell with
  | nil => cases cell <;> simp_all [safe,check,fits]
  | cons e es ih =>
    have tail : ∀ v, Event.write (some v) ∈ es → p v :=
      fun v h => writers v (List.mem_cons_of_mem _ h)
    cases e with
    | clear => exact ih (cell := none) rfl tail ok
    | write x =>
      apply ih (cell := x) _ tail ok
      cases x with
      | none => rfl
      | some v => exact writers v (by simp)
    | expose =>
      simp only [check,Bool.and_eq_true] at ok
      refine ⟨?_,ih first tail ok.2⟩
      cases cell <;> simp_all [fits]

-- A public accessor has the empty trace after construction.
example : ¬safe (fun _ : Nat => True) false none [] := by simp [safe,fits]
example : ¬safe (fun _ : Nat => True) false none [.expose,.write (some 1)] := by
  simp [safe,fits]
#print axioms sound
end ReaderPhase
namespace ReaderPhase
theorem necessary {p : V → Prop} {es : List (Event V)} {cell : Option V}
    (ok : safe p nullable cell es) : check nullable cell.isNone es = true := by
  induction es generalizing cell with
  | nil => cases cell <;> simp_all [safe,check,fits]
  | cons e es ih =>
    cases e with
    | clear => exact ih (cell := none) ok
    | write x => exact ih (cell := x) ok
    | expose =>
      simp only [safe] at ok
      simp only [check,Bool.and_eq_true]
      refine ⟨?_,ih ok.2⟩
      cases cell <;> simp_all [fits]
#print axioms necessary

structure Row where
  owner : String
  name : String
  nullable : Bool
  phase : String
  deriving Lean.FromJson

def traces (r : Row) : List (List (Event Unit)) :=
  match r.phase with
  | "required" => [[.write (some ())]]
  | "optional" => [[.write (some ())],[.write none]]
  | "setter" => [[],[.write (some ())]]
  | "nullableSetter" => [[],[.write (some ())],[.write none]]
  | _ => []

def passes (r : Row) :=
  !(traces r).isEmpty && (traces r).all (check r.nullable true)
end ReaderPhase
open ReaderPhase

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Row))
  unless rows.length == 14 && (rows.map fun r => (r.owner,r.name)).eraseDups.length == 14 &&
     rows.all passes do throw (IO.userError "reader")
  for r in rows do
    if r.nullable then
      if passes {r with nullable := false} then throw (IO.userError "nil lost")
    else
      for t in traces r do
        if check false true (.expose :: t) || check false true (t ++ [.clear]) then
          throw (IO.userError "absent field")
  IO.println (rows.length,(rows.filter Row.nullable).length,(rows.flatMap traces).length)

namespace ReaderPhase
theorem nullableClosed {p : V → Prop} {es : List (Event V)} {cell : Option V}
    (first : fits p true cell)
    (writers : ∀ v, Event.write (some v) ∈ es → p v) :
    safe p true cell es := by
  apply sound first writers
  suffices ∀ b, check true b es = true from this _
  clear writers
  induction es with
  | nil => simp [check]
  | cons e es ih => cases e <;> simp [check,ih]

theorem noExposureBeforeWrite {p : V → Prop} {es : List (Event V)} :
    ¬safe p false none (.expose :: es) := by simp [safe,fits]
#print axioms nullableClosed
end ReaderPhase
