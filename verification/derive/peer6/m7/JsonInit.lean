import JsonLife
namespace JsonInit
open Body JsonLife JsonFrame Terminal Correlated

def first (k : Keys) (sym : String) : Expr :=
  .node "put" k.code [.node "call" sym [.node "get" "code" []]]

def second (k : Keys) : Expr :=
  .node "put" k.desc [.node "get" "description" []]

def writes (w : World) (n : Nat) (k : Keys) (sym : String) : M V := do
  let _ ← eval w (n+3) (first k sym)
  eval w (n+3) (second k)

theorem effect {s : State} {w : World} {c d sym} (k : Keys) (n : Nat)
    (code : Body.read s.locals "code" = .sym c)
    (desc : Body.read s.locals "description" = .str d)
    (convert : (invoke w sym (.sym c) []).run s = (.ok (.sym c),s)) :
    (writes w n k sym).run s = (.ok (.str d), {s with heap := init k s.heap c d}) := by
  have step : (eval w (n+2) (.node "call" sym [.node "get" "code" []])).run s =
      (.ok (.sym c),s) := by
    change (invoke w sym (Body.read s.locals "code") []).run s = _
    rwa [code]
  have one : (eval w (n+3) (first k sym)).run s =
      (.ok (.sym c), {s with heap := write s.heap k.code (.sym c)}) := by
    change ((eval w (n+2) (.node "call" sym [.node "get" "code" []]) >>= fun v => do
      modify fun t => {t with heap := write t.heap k.code v}
      pure v : M V).run s) = _
    rw [Factory.bindStep,step]
    rfl
  unfold writes
  rw [Factory.bindStep,one]
  change (.ok (Body.read s.locals "description"),
    {s with heap := write (write s.heap k.code (.sym c)) k.desc (Body.read s.locals "description")}) =
      ((Except.ok (.str d) : Except Exit V), {s with heap := init k s.heap c d})
  rw [desc]
  rfl
#print axioms effect
end JsonInit

namespace JsonInit
open Body JsonLife JsonFrame Terminal Correlated

-- Ordinary new binds both parameters and runs the two body statements
-- before StandardError#initialize and the return from new.
structure Construction (k : Keys) (code text : String) (out : Body.Map) where
  w : World
  sym : String
  fuel : Nat
  entry : State
  post : State
  codeArg : Body.read entry.locals "code" = .sym code
  descArg : Body.read entry.locals "description" = .str text
  convert : (invoke w sym (.sym code) []).run entry = (.ok (.sym code),entry)
  run : (writes w fuel k sym).run entry = (.ok (.str text),post)
  finish : Later k post.heap out

theorem ready (x : Construction k code text out) :
    ∃ h, Later k (init k h code text) out := by
  have e := (effect k x.fuel x.codeArg x.descArg x.convert).symm.trans x.run
  have h := congrArg (fun p => p.2.heap) e
  refine ⟨x.entry.heap,?_⟩
  change init k x.entry.heap code text = x.post.heap at h
  rw [h]
  exact x.finish

theorem result {w fuel site code arg msg s v t k u}
    (input : IsText (Body.read s.locals arg) ∨ Body.read s.locals arg = .null)
    (ok : Allows w fuel (Factory.make site code arg msg) s (.normal v) t)
    (ctor : ∀ text, (invoke w site w.self [.sym code,.str text]).run s = (.ok v,t) →
      Nonempty (Construction k code text t.heap))
    (after : Later k t.heap u)
    (args : List Val) (r : Val)
    (normal : RestFrame.Run JsonFrame.Step Done args (start k u) r) :
    ∃ d, r = .record (.str code) (some (.str d)) ∧ Bound r := by
  apply fromFactory input ok _ after args r normal
  intro text call
  obtain ⟨x⟩ := ctor text call
  exact ready x
#print axioms result
end JsonInit
