import KwBranch
namespace KwFrame
open KwBranch

abbrev Fields (α : Type) := String → Option α

def overlay (base supplied : Fields α) : Fields α := fun key =>
  match supplied key with
  | none => base key
  | some v => some v

def Typed (P : α → Prop) (f : Fields α) :=
  ∀ key v, f key = some v → P v

theorem merged (defaults : Typed P base) (input : Typed K supplied) :
    Typed (fun v => P v ∨ K v) (overlay base supplied) := by
  intro key v h
  unfold overlay at h
  cases eq : supplied key with
  | none => exact Or.inl (defaults key v (by simpa [eq] using h))
  | some x =>
    have xv : x = v := by simpa [eq] using h
    exact Or.inr (input key v (by rw [eq,xv]))

theorem generic {P : α → Prop} {render : Fields α → β → Prop} {result : β → Prop}
    (api : ∀ (K : α → Prop) f y, Typed (fun v => P v ∨ K v) f → render f y → result y)
    (defaults : Typed P base) (args : Typed K supplied)
    (normal : render (overlay base supplied) out) : result out :=
  api K _ _ (merged defaults args) normal

example : overlay (fun _ => some true) (fun _ => some false) "data" = some false := rfl

def rewrite (r : Row) :=
  if r.prior.contains "?title:" then r.prior
  else "[K] " ++ r.prior.replace "**untyped" "**K"

def check (r : Row) :=
  r.prior.contains "**untyped" && r.decoded == [rewrite r]

#print axioms generic
end KwFrame

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List KwBranch.Row))
  unless rows.length == 84 && rows.all KwFrame.check &&
      (rows.filter fun r => r.decoded != [r.prior]).length == 66 do
    throw (IO.userError "frame")
  for r in rows do
    if KwFrame.check { r with decoded := ["[K] " ++ r.prior.replace "**untyped" "**String"] } then
      throw (IO.userError "fixed substitution")
  IO.println "66 generic, 18 explicit controls, 84 rejected substitutions"
