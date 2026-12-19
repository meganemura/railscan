import RaiseTail
open Body ExitContract
namespace NilGuard

-- Holes are keyed by source spans. A plugging may contain arbitrary effects.
inductive Shape where
  | skip
  | fail (site arg : String)
  | test (pred : String) (yes no : Shape)
  | pre (key : String) (rest : Shape)
  deriving Lean.FromJson

def lower (plug : String → Expr) : Shape → Expr
  | .skip => .node "nil" "" []
  | .fail site arg => .node "raise" site [plug arg]
  | .test pred yes no => .node "if" "" [plug pred,lower plug yes,lower plug no]
  | .pre key rest => .node "seq" "" [plug key,lower plug rest]

def valid (w : World) (plug : String → Expr) : Shape → Prop
  | .skip => True
  | .fail site arg => w.permits site w.self = true ∧
      ∀ n s, Early (eval w n (plug arg)) s (fun _ => False)
  | .test pred yes no => (∀ n s, Early (eval w n (plug pred)) s (· = .null)) ∧
      valid w plug yes ∧ valid w plug no
  | .pre key rest => (∀ n s, Early (TailExit.sequence (eval w n) [plug key]) s (· = .null)) ∧
      valid w plug rest

theorem sound {w plug tree} (ok : valid w plug tree) :
    ∀ n s, Bound w n (lower plug tree) s (· = .null) := by
  induction tree with
  | skip =>
    intro n s v t h
    cases n with
    | zero => cases h.1
    | succ =>
      have eq := h.1
      change (Outcome.normal V.null,s) = (Outcome.normal v,t) at eq
      cases eq
      rfl
  | fail site arg =>
    intro n s v t h
    cases n with
    | zero => cases h.1
    | succ n => exact False.elim (RaiseTail.noNormal ok.1 (ok.2 n s) v t h)
  | test pred yes no left right =>
    intro n s
    cases n with
    | zero => intro v t h; cases h.1
    | succ n =>
      apply branchBound (ok.1 n s)
      intro x u _
      split
      · exact left ok.2.1 n u
      · exact right ok.2.2 n u
  | pre key rest ih =>
    intro n s
    cases n with
    | zero => intro v t h; cases h.1
    | succ n => exact seqBound (ok.1 n s) (fun _ u _ => ih ok.2 n u)

#print axioms sound
end NilGuard

namespace NilGuard
structure Case where
  tree : Shape
  result : String
  deriving Lean.FromJson

def check (c : Case) := c.result == "nil"

theorem decoded {c : Case} (cert : check c = true) (ok : valid w plug c.tree)
    (exit : Allows w n (lower plug c.tree) s (.normal v) t) :
    c.result = "nil" ∧ v = .null :=
  ⟨beq_iff_eq.mp cert,sound ok n s v t exit⟩

theorem prefixBypass (w : World) (s : State) :
    ¬ Bound w 3 (lower (fun _ => .node "return" "" [.node "true" "" []])
      (.pre "early" .skip)) s (· = .null) := by
  intro h
  have e := h (.bool true) s ⟨rfl,by simp⟩
  cases e
#print axioms decoded
#print axioms prefixBypass
end NilGuard

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List NilGuard.Case))
  IO.println (Lean.toJson (cs.map NilGuard.check)).compress
