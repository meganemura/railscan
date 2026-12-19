import EachCleanup
open Body EachOrigin EachCleanup
namespace EachFirst

theorem immediate {w : World} (h : w.permits key (.array (x::xs)) = true)
    (halt : (yieldOne go name x b).run s = (.ok (.error (.brk v)),u)) :
    (block go w "each" key (.array (x::xs)) name b).run s = (.ok v,u) := by
  rw [unfoldEach h, bindRun]
  have inner : (loop go name b (x::xs)).run s = (.ok (some v,[]),u) := by
    rw [cons,bindRun,halt]
    rfl
  rw [inner]
  rfl

theorem echo (w : World) (s : State) (x : V) :
    (yieldOne (eval w 2) "arg" x (.node "break" "" [.node "get" "arg" []])).run s =
    (.ok (.error (Exit.brk x)),restore s "arg" (enter s "arg" x)) := by
  let out (old : Option V) : State :=
    {s with locals := match old with
      | some v => write (enter s "arg" x).locals "arg" v
      | none => (enter s "arg" x).locals.filter (·.1 != "arg")}
  change (Except.ok (ε := Exit) (Except.error (α := V) (Exit.brk x)),out (s.locals.lookup "arg")) = _
  unfold restore
  cases hs : s.locals.lookup "arg" <;> rfl

theorem first {w : World} (s : State) (h : w.permits key (.array (x::xs)) = true) :
    (block (eval w 2) w "each" key (.array (x::xs)) "arg"
      (.node "break" "" [.node "get" "arg" []])).run s =
    (.ok x,restore s "arg" (enter s "arg" x)) :=
  immediate h (echo w s x)

theorem bare {w : World} (s : State) (h : w.permits key (.array (x::xs)) = true) :
    (block (eval w 2) w "each" key (.array (x::xs)) ""
      (.node "break" "" [.node "nil" "" []])).run s =
    (.ok .null,s) := by
  apply immediate h
  rfl

theorem empty {w : World} (s : State) (h : w.permits key (.array []) = true) :
    (block go w "each" key (.array []) name b).run s = (.ok (.array []),s) := by
  rw [unfoldEach h]
  rfl

#print axioms first
#print axioms bare
#print axioms empty
end EachFirst

namespace EachFirst
inductive Atom where
  | number | text | absent | falseValue
  deriving Lean.FromJson

def value : Atom → V
  | .number => .num 1
  | .text => .str "s"
  | .absent => .null
  | .falseValue => .bool false

def label : Atom → String
  | .number => "::Integer"
  | .text => "::String"
  | .absent => "nil"
  | .falseValue => "false"

def accepts : String → V → Prop
  | "::Integer", .num _ | "::String", .str _ | "nil", .null
  | "false", .bool false | "::Array[bot]", .array [] => True
  | _,_ => False

def render (echoArg : Bool) : List Atom → String
  | [] => "::Array[bot]"
  | a::_ => if echoArg then label a else "nil"

def run (w : World) (key : String) (s : State) (echoArg : Bool) (xs : List Atom) :=
  let b : Expr := if echoArg then .node "get" "arg" [] else .node "nil" "" []
  (block (eval w 2) w "each" key (.array (xs.map value))
    (if echoArg then "arg" else "") (.node "break" "" [b])).run s

theorem rendered {w : World} (key : String) (s : State) (mode : Bool) (xs : List Atom)
    (h : w.permits key (.array (xs.map value)) = true) :
    ∃ v t, run w key s mode xs = (.ok v,t) ∧ accepts (render mode xs) v := by
  cases xs with
  | nil =>
    refine ⟨.array [],s,?_,True.intro⟩
    exact empty s h
  | cons x xs =>
    change w.permits key (.array (value x::xs.map value)) = true at h
    cases mode with
    | false => exact ⟨.null,s,bare s h,True.intro⟩
    | true =>
      refine ⟨value x,_,first s h,?_⟩
      cases x <;> exact True.intro

#print axioms rendered
end EachFirst

structure Input where
  echoArg : Bool
  items : List EachFirst.Atom
  deriving Lean.FromJson

def main (args : List String) : IO Unit := do
  let data ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse data >>= Lean.fromJson? (α := List Input))
  IO.println (Lean.toJson (rows.map fun i => EachFirst.render i.echoArg i.items)).compress
