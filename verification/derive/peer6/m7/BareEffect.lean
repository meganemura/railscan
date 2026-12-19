import EachCleanup
open Body EachOrigin EachCleanup
namespace BareEffect

-- No assumption on normal values, receivers, or post-state.
def Safe (x : M V) :=
  ∀ s v t, x.run s = (.error (.brk v),t) → v = .null

theorem bind {x : M V} {k : V → M V} (a : Safe x) (b : ∀ v, Safe (k v)) :
    Safe (x >>= k) := by
  intro s v t run
  rw [bindRun] at run
  generalize h : x.run s = p at run
  obtain ⟨o,u⟩ := p
  cases o with
  | ok w => exact b w u v t run
  | error e => cases run; exact a _ _ _ h

theorem direct : Safe (throw (.brk .null)) := by
  intro s v t run
  cases run
  rfl

theorem noExit (x : V) : Safe (pure x) := by
  intro s v t run
  cases run

theorem cleanup {x z : M V} (a : Safe x) (b : Safe z) :
    Safe (Cleanup.scope x z) := by
  intro s v t run
  generalize h : x.run s = p
  obtain ⟨o,u⟩ := p
  by_cases miss : o = .error .unknown
  · subst o
    rw [Cleanup.unavailable h] at run
    cases run
  rw [Cleanup.effect h miss] at run
  generalize g : z.run u = q at run
  obtain ⟨r,w⟩ := q
  cases r with
  | ok x => cases run; exact a _ _ _ h
  | error e => cases run; exact b _ _ _ g

theorem cert {go : Expr → M V} (h : Safe (go b)) :
    ∀ x u, Reach go name b xs s x u →
      ExitStack.Cert (expected u name (fun _ => True) (fun _ v => v = .null))
        (go b) (enter u name x) := by
  intro x u _ o t run _
  cases o with
  | ok => trivial
  | error e => cases e <;> first | trivial | exact h _ _ _ run

#print axioms cert
end BareEffect

namespace BareEffect
theorem send (w : World) (key : String) :
    Safe (invoke w key w.self []) := by
  intro s v t run
  change (Body.finish (w.send key w.self [] s.heap)).run s = _ at run
  generalize w.send key w.self [] s.heap = z at run
  cases z with
  | none => cases run
  | some p =>
    obtain ⟨o,m⟩ := p
    cases o <;> cases run

inductive Tree where
  | effect (key : String)
  | bare
  | skip
  | seq (a b : Tree)
  | guard (cond yes no : Tree)
  | ensure (body after : Tree)
  deriving Lean.FromJson

def evalTree (w : World) : Tree → M V
  | .effect k => invoke w k w.self []
  | .bare => throw (.brk .null)
  | .skip => pure .null
  | .seq a b => evalTree w a >>= fun _ => evalTree w b
  | .guard c a b => evalTree w c >>= fun x => if truthy x then evalTree w a else evalTree w b
  | .ensure a b => Cleanup.scope (evalTree w a) (evalTree w b)

theorem tree (w : World) (e : Tree) : Safe (evalTree w e) := by
  induction e with
  | effect => exact send _ _
  | bare => exact direct
  | skip => exact noExit _
  | seq _ _ a b => exact bind a (fun _ => b)
  | guard _ _ _ c a b =>
    simp only [evalTree]
    apply bind c
    intro v
    split <;> assumption
  | ensure _ _ a b => exact cleanup a b

#print axioms tree
end BareEffect

namespace BareEffect
-- Match a concrete run using a per-run oracle. Summary keys may depend
-- on the execution, and the simulated state need not equal the real one.
theorem transfer (e : Tree) {body : M V}
    (sim : ∀ s r t, body.run s = (r,t) →
      ∃ (w : World) (u q : State), (evalTree w e).run u = (r,q)) : Safe body := by
  intro s v t run
  obtain ⟨w,u,q,h⟩ := sim s _ t run
  exact tree w e u v q h

def keys : Tree → List String
  | .effect k => [k]
  | .bare | .skip => []
  | .seq a b | .ensure a b => keys a ++ keys b
  | .guard c a b => keys c ++ keys a ++ keys b
#print axioms transfer
end BareEffect

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List BareEffect.Tree))
  IO.println (Lean.toJson (rows.map BareEffect.keys)).compress
