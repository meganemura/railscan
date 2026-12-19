import RaiseTail
import EntryJoin
open Body ExitContract
namespace ConstantExit

inductive Tree where
  | lookup (key : String)
  | abort (key : String) (arg : Expr)
  | branch (test : Expr) (yes no : Tree)
  | pre (xs : List Expr) (tail : Tree)

def lower : Tree → Expr
  | .lookup k => .node "constant" k []
  | .abort k a => .node "raise" k [a]
  | .branch p l r => .node "if" "" [p, lower l, lower r]
  | .pre xs t => .node "seq" "" (xs ++ [lower t])

def Safe (w : World) (p : V → Prop) : Tree → Prop
  | .lookup k => ∀ heap v post, w.send k w.self [] heap = some (.ok v,post) → p v
  | .abort k a => w.permits k w.self = true ∧ ∀ n s, Early (eval w n a) s (fun _ => False)
  | .branch test l r => (∀ n s, Early (eval w n test) s p) ∧ Safe w p l ∧ Safe w p r
  | .pre xs t => (∀ n s, Early (TailExit.sequence (eval w n) xs) s p) ∧ Safe w p t

theorem bound {w : World} {p : V → Prop} (safe : Safe w p t) :
    ∀ n s, Bound w n (lower t) s p := by
  induction t with
  | lookup k =>
    intro n s v post h
    cases n with
    | zero => cases h.1
    | succ n =>
      have e := h.1
      change Terminal.outcome ((finish (w.send k w.self [] s.heap)).run s) = _ at e
      generalize eq : w.send k w.self [] s.heap = res at e
      match res with
      | none | some (.error _,_) => cases e
      | some (.ok _,_) => cases e; exact safe _ _ _ eq
  | abort k a =>
    intro n s v post h
    cases n with
    | zero => cases h.1
    | succ n => exact False.elim (RaiseTail.noNormal safe.1 (safe.2 n s) v post h)
  | branch test l r left right =>
    intro n s
    cases n with
    | zero => intro v u h; cases h.1
    | succ n =>
      apply branchBound (safe.1 n s)
      intro x u _
      split
      · exact left safe.2.1 n u
      · exact right safe.2.2 n u
  | pre xs t ih =>
    intro n s
    cases n with
    | zero => intro v u h; cases h.1
    | succ n => exact seqBound (safe.1 n s) fun _ u _ => ih safe.2 n u
#print axioms bound
end ConstantExit
