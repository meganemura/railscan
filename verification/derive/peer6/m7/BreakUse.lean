import EachFirst
open Body EachFirst
namespace BreakUse

def literal : Atom → Expr
  | .number => .node "int" "1" []
  | .text => .node "str" "s" []
  | .absent => .node "nil" "" []
  | .falseValue => .node "false" "" []

def stop (w : World) (a : Atom) (xs : List V) :=
  block (eval w 2) w "each" "array" (.array xs) ""
    (.node "break" "" [literal a])

theorem literalResult {w : World} (a : Atom) (s : State)
    (permit : w.permits "array" (.array (x::xs)) = true) :
    (stop w a (x::xs)).run s = (.ok (value a),s) := by
  apply immediate permit
  cases a <;> rfl

inductive Use where
  | done
  | bindLocal (next : Use)
  | field (next : Use)
  | tuple (next : Use)
  | overwrite (a : Atom) (next : Use)
  deriving Lean.FromJson

def use (w : World) : Use → V → M V
  | .done,v => pure v
  | .bindLocal n,v => do
    modify fun s => {s with locals := write s.locals "x" v}
    let x ← eval w 1 (.node "get" "x" [])
    use w n x
  | .field n,v => do
    modify fun s => {s with heap := write s.heap "@saved" v}
    let x ← eval w 1 (.node "field" "@saved" [])
    use w n x
  | .tuple n,v => use w n (.array [v])
  | .overwrite a n,_ => use w n (value a)

def shape : Use → V → V
  | .done,v => v
  | .bindLocal n,v | .field n,v => shape n v
  | .tuple n,v => shape n (.array [v])
  | .overwrite a n,_ => shape n (value a)

theorem exactUse (w : World) (u : Use) (s : State) (v : V) :
    ∃ t, (use w u v).run s = (.ok (shape u v),t) := by
  induction u generalizing s v with
  | done => exact ⟨s,rfl⟩
  | bindLocal n ih => exact ih {s with locals := write s.locals "x" v} v
  | field n ih => exact ih {s with heap := write s.heap "@saved" v} v
  | tuple n ih => exact ih s (.array [v])
  | overwrite a n ih => exact ih s (value a)

inductive Matches : String → V → Prop where
  | atom : accepts t v → Matches t v
  | tuple : Matches t v → Matches ("[" ++ t ++ "]") (.array [v])

def printType : Use → String → String
  | .done,t => t
  | .bindLocal n,t | .field n,t => printType n t
  | .tuple n,t => printType n ("[" ++ t ++ "]")
  | .overwrite a n,_ => printType n (label a)

theorem atom (a : Atom) : Matches (label a) (value a) := by
  apply Matches.atom
  cases a <;> trivial

theorem transfer (u : Use) (pre : Matches t v) :
    Matches (printType u t) (shape u v) := by
  induction u generalizing t v with
  | done => exact pre
  | bindLocal n ih | field n ih => exact ih pre
  | tuple n ih => exact ih (.tuple pre)
  | overwrite a n ih => exact ih (atom a)

theorem generated {w : World} (a : Atom) (u : Use) (s : State)
    (permit : w.permits "array" (.array (x::xs)) = true) :
    ∃ v t, (stop w a (x::xs) >>= use w u).run s = (.ok v,t) ∧
      Matches (printType u (label a)) v := by
  obtain ⟨t,h⟩ := exactUse w u s (value a)
  refine ⟨_,t,?_,transfer u (atom a)⟩
  rw [EachOrigin.bindRun,literalResult a s permit]
  exact h

#print axioms generated
end BreakUse
open BreakUse
structure TestCase where
  result : Atom
  consumer : Use
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List TestCase))
  IO.println (Lean.toJson (rows.map fun r => printType r.consumer (label r.result))).compress
