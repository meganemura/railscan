import Body
open Body

-- This entry is synthetic. It proves nothing about the actual callers.
def opaqueWorld : World :=
  ⟨.obj 0,fun _ _ _ _ => none,fun _ _ => false,fun _ => none,fun _ => none⟩

def normal? (t : Body.Expr) : Option (V × State) :=
  match Body.run opaqueWorld 128 t {} with
  | (.normal v,s) => some (v,s)
  | _ => none

theorem normal_sound {t v post} (ok : normal? t = some (v,post)) :
    Body.Allows opaqueWorld 128 t {} (.normal v) post := by
  unfold normal? at ok
  split at ok <;> simp at ok
  obtain ⟨rfl,rfl⟩ := ok
  exact ⟨by assumption,by intro h; cases h⟩

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let t ← IO.ofExcept (Lean.Json.parse line >>= Lean.fromJson? (α := Body.Expr))
    match normal? t with
    | some (v,post) => IO.println (Lean.toJson (v,post.locals,post.heap)).compress
    | none => IO.println "null"

theorem normal_exists {t} (ok : (normal? t).isSome = true) :
    ∃ v post, Body.Allows opaqueWorld 128 t {} (.normal v) post := by
  cases h : normal? t with
  | none => simp [h] at ok
  | some p => exact ⟨p.1,p.2,normal_sound h⟩
