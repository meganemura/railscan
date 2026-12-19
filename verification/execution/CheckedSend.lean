import More
import PeerSend
open Body
namespace Terminal

def verifiedShape : Expr → Bool
  | .node "seq" "" [.node "call" _ (r :: args)] =>
    extended 128 r && args.all (extended 128)
  | _ => false

theorem typed (ok : Send.check row = true)
    (dispatch : ∀ kind, Send.decode row.ty = some kind → Send.supports row.method kind = true →
      Send.Contract w row.key kind member)
    (clean : verifiedShape row.ir = true)
    (run : Allows w fuel row.ir s (.normal v) post) :
    Send.denotes member row.ty post.heap v := by
  apply Send.checked ok dispatch _ run
  intro r args eq
  rw [eq] at clean
  simp [verifiedShape,direct] at clean
  exact noReturn (extendedSound 128 r clean.1) (fun e h => extendedSound 128 e (clean.2 e h))

#print axioms typed
end Terminal

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Send.Row))
  let kept := rows.filter Send.check
  let checked := kept.filter (fun r => Terminal.verifiedShape r.ir)
  for r in checked do
    let bad := Terminal.direct r.key (.node "return" "" [.node "nil" "" []]) []
    if Terminal.verifiedShape bad then throw (IO.userError "ret accepted")
  IO.println (checked.map (·.line))
