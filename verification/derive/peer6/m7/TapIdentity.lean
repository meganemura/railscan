import Lean.Data.Json
namespace TapIdentity

inductive Exit (α : Type) where
  | normal (value : α)
  | skip (value : α)
  | escape (value : α)
  | raised

inductive Tap : α → Exit α → Exit α → Prop where
  | done : Tap x (.normal y) (.normal x)
  | skip : Tap x (.skip y) (.normal x)
  | escape : Tap x (.escape y) (.normal y)
  | raised : Tap x .raised .raised

def localOnly : Exit α → Prop
  | .escape _ => False
  | _ => True

theorem preserves (t : Tap x b (.normal v)) (h : localOnly b) : v = x := by
  cases t <;> first | rfl | contradiction

inductive Stack : α → List (Exit α) → α → Prop where
  | empty : Stack x [] x
  | step : Tap x b (.normal y) → Stack y bs z → Stack x (b::bs) z

theorem transport {allowed : α → Prop} (superResult : allowed x)
    (run : Stack x bs z) (safe : ∀ b ∈ bs, localOnly b) : allowed z := by
  induction run with
  | empty => exact superResult
  | step t _ ih =>
    apply ih
    · rw [preserves t (safe _ (by simp))]
      exact superResult
    · exact fun b h => safe b (by simp [h])

example : Tap true (.escape false) (.normal false) := .escape
#print axioms transport

structure Certificate where
  exits : List String
  dispatch : Bool
  localBlock : Bool
  distinct : Bool
  deriving Lean.FromJson

def pinnedExits := ["CONTINUE", "CONTINUE", "STOP", "CONTINUE"]

def check (c : Certificate) :=
  c.exits == pinnedExits && c.dispatch && c.localBlock && c.distinct && !c.exits.isEmpty &&
  c.exits.all (fun s => s == "STOP" || s == "CONTINUE")

theorem accepted (ok : check c = true) (orig : x ∈ c.exits)
    (t : Tap x b (.normal v)) (h : localOnly b) :
    v = "STOP" ∨ v = "CONTINUE" := by
  rw [preserves t h]
  simp only [check,Bool.and_eq_true] at ok
  simpa using List.all_eq_true.mp ok.2 x orig
#print axioms accepted
end TapIdentity

def main (args : List String) : IO Unit := do
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List TapIdentity.Certificate))
  IO.println (Lean.toJson (cs.map TapIdentity.check)).compress
