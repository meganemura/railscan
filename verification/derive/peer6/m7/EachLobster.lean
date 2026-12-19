import EachCleanup
import LobsterLoop
open Body EachOrigin EachCleanup
namespace EachLobster

def scalar : V → LobsterLoop.V
  | .num _ => .number
  | .str _ => .text
  | .sym _ => .sym
  | .null => .nil
  | .bool true => .yes
  | _ => .other

def row : V → LobsterLoop.V
  | .array fields => .tuple (fields.map scalar)
  | _ => .other

def project : V → LobsterLoop.V
  | .array vs => .array (vs.map row)
  | v => scalar v

def Bare (go : Expr → M V) (name : String) (b : Expr) (xs : List V) (s : State) :=
  ∀ x u, Reach go name b xs s x u →
    ExitStack.Cert (expected u name (fun _ => True) (fun _ v => v = .null))
      (go b) (enter u name x)

theorem toLoop {w : World}
    (permit : w.permits key (.array xs) = true)
    (cert : Bare go name b xs s)
    (run : (block go w "each" key (.array xs) name b).run s = (.ok v,t)) :
    LobsterLoop.Loop P (project (.array xs)) (project v) := by
  rcases origin (inv := fun _ => True) (jump := fun _ v => v = .null)
    permit (fun x u r _ => cert x u r) trivial run with ⟨rfl,_⟩ | rfl
  · exact .exhausted
  · exact .bare

theorem traffic {w : World}
    (shape : LobsterLoop.palette (project (.array xs)))
    (permit : w.permits key (.array xs) = true)
    (cert : Bare go name b xs s)
    (run : (block go w "each" key (.array xs) name b).run s = (.ok v,t)) :
    LobsterLoop.palette (project v) ∨ project v = .yes ∨ project v = .nil :=
  LobsterLoop.trafficReturn (.final shape (toLoop permit cert run))

-- An explicit reverse traversal contract, not Body.block on a reversed receiver.
def reverseResult (xs : List V) (o : Option V) := o.getD (.array xs)

theorem votes
    (acc : LobsterLoop.Accumulate c entries)
    (sorted : List.Perm ys entries)
    (rows : xs.map row = ys.map LobsterLoop.pair)
    (cert : Bare go name b xs.reverse s)
    (walk : Walk go name b xs.reverse s o t) :
    LobsterLoop.votes (LobsterLoop.keyBound c) (project (reverseResult xs o)) ∨
      project (reverseResult xs o) = .nil := by
  have typed := restricted (inv := fun _ => True) (jump := fun _ v => v = .null)
    walk trivial (fun x u r _ => cert x u r)
  apply LobsterLoop.voteReturn (LobsterLoop.counts acc) sorted
  cases o with
  | none =>
    change LobsterLoop.Loop _ _ (.array (xs.map row))
    rw [rows]
    exact .exhausted
  | some v =>
    change v = .null at typed
    subst v
    exact .bare

#print axioms traffic
#print axioms votes
end EachLobster

namespace EachLobster

-- The continuation sees effects of the loop, but not its discarded result.
theorem slug {w : World} {tail : M V}
    (permit : w.permits key (.array xs) = true)
    (cert : Bare go name b xs s)
    (finish : ∀ u v t, (block go w "each" key (.array xs) name b).run s = (.ok v,u) →
      ∀ r, tail.run u = (.ok r,t) → ∃ str, r = .str str)
    (run : (block go w "each" key (.array xs) name b >>= fun _ => tail).run s = (.ok v,t)) :
    project v = .text := by
  rw [bindRun] at run
  generalize h : (block go w "each" key (.array xs) name b).run s = p at run
  obtain ⟨r,u⟩ := p
  cases r with
  | error e => cases run
  | ok ignored =>
    obtain ⟨str,rfl⟩ := finish u ignored t h v run
    exact LobsterLoop.slugReturn (.suffix (toLoop (P := fun _ => True) permit cert h))

#print axioms slug
end EachLobster
