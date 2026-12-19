import Clean
import Translation
open Body Lean
namespace GemTerminal

def checked (actual evidence : Expr) : Bool :=
  Translation.same actual evidence &&
    match evidence with
    | .node "nil" "" [] => true
    | .node "seq" "" [.node "call" _ (r :: args)] =>
      Terminal.check 64 r && args.all (Terminal.check 64)
    | _ => false

theorem empty {actual : Expr} {w n s v post}
    (cert : checked actual (.node "nil" "" []) = true)
    (ok : Allows w n actual s (.normal v) post) : v = .null ∧ post = s := by
  have eq := (Translation.exactTree actual _).mp (Bool.and_eq_true_iff.mp cert).1
  rw [eq] at ok
  have h := ok.1
  cases n with
  | zero => cases h
  | succ n =>
    change (Outcome.normal V.null,s) = (Outcome.normal v,post) at h
    cases h
    exact ⟨rfl,rfl⟩

theorem sent {actual : Expr} {key receiver args w n s v post}
    (cert : checked actual (Terminal.direct key receiver args) = true)
    (ok : Allows w n actual s (.normal v) post) :
    ∃ recv argv before, w.send key recv argv before = some (.ok v,post.heap) := by
  have eq := (Translation.exactTree actual _).mp (Bool.and_eq_true_iff.mp cert).1
  rw [eq] at ok
  have inputs : Terminal.check 64 receiver = true ∧ args.all (Terminal.check 64) = true :=
    Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp cert).2
  exact Terminal.terminal (Terminal.noReturn (Terminal.checked 64 _ inputs.1)
    (fun a h => Terminal.checked 64 _ (List.all_eq_true.mp inputs.2 a h))) ok

#print axioms empty
#print axioms sent
structure Row where
  actual : Expr
  evidence : Expr
  deriving FromJson
end GemTerminal

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let .ok row := Json.parse line >>= (fromJson? (α := GemTerminal.Row))
      | throw (IO.userError "invalid pair")
    IO.println (GemTerminal.checked row.actual row.evidence)
