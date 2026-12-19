import Lean.Data.Json

namespace Exits

inductive Exit where
  | normal (ty : String)
  | ret (ty : String)
  | raised (kind : String)
  | unknown
  deriving DecidableEq, Repr

inductive Op where
  | seq | write | either | both | fallback | rescueArg | ensure
  deriving Lean.FromJson, Lean.ToJson

inductive Expr where
  | atom (name : String)
  | returning (body : Expr)
  | scoped (key : String) (body : Expr)
  | invoke (key : String) (body : Expr)
  | binary (op : Op) (lhs rhs : Expr)
  deriving Lean.FromJson, Lean.ToJson

open Exit

-- API assumptions describe normal values. Calls may also raise.
def values (live : String → Bool) (s : String) : List Exit :=
  match s with
  | "string" => [normal "::String"]
  | "nil" => [normal "nil"]
  | "false" => [normal "false"]
  | "true" => [normal "true"]
  | "raise" => [raised "RuntimeError"]
  | "raiseArg" => [raised "ArgumentError"]
  | _ =>
    if !live s || ((s == "redirect_back" || s == "redirect_back_or_to") && !live "redirect_to") then [unknown] else
    let t := match s with
      | "ActiveModel.Errors.add" => normal "::ActiveModel::Error"
      | "AR.string" => normal "::String"
      | "AR.predicate" => normal "bool"
      | "opaque_effect" => normal "discarded"
      | "writer" => normal "ignored"
      | "scalarParam" => normal "::String"
      | "head" => normal "true"
      | "render" => normal "::String"
      | "redirect_to" | "redirect_back" | "redirect_back_or_to" => normal "::Integer"
      | _ => unknown
    [t,raised "ArgumentError",raised "other"]

def resumeCaller : Exit → Exit
  | ret t => normal t
  | x => x

def returning : Exit → Exit
  | normal t => ret t
  | x => x

-- none selects the original path. some f evaluates the continuation
-- and passes its completion to f.
def next (op : Op) (x : Exit) : Option (Exit → Exit) :=
  match op,x with
  | .ensure, _ => some fun y => match y with
      | normal _ => x
      | _ => y
  | .write, normal t => some fun y => match y with
      | normal _ => normal t
      | _ => y
  | .seq, normal _ => some id
  | .both, normal t => if t == "nil" || t == "false" then none else some id
  | .fallback, normal t => if t == "nil" || t == "false" then some id else none
  | .rescueArg, raised "ArgumentError" => some id
  | _,_ => none

def merge (op : Op) (xs ys : List Exit) : List Exit :=
  match op with
  | .either => xs ++ ys
  | _ => xs.flatMap fun x => match next op x with
    | none => [x]
    | some f => ys.map f

def run (live : String → Bool) : Expr → List Exit
  | .atom s => values live s
  | .scoped key e => if live key then run live e else [unknown]
  | .invoke key e => if live key then (run live e).map resumeCaller else [unknown]
  | .returning e => (run live e).map returning
  | .binary op a b => merge op (run live a) (run live b)

-- Independent choices over the flag overapproximate correlated tests.
inductive Eval (live : String → Bool) : Expr → Exit → Prop where
  | leaf : v ∈ values live s → Eval live (.atom s) v
  | selected : live key = true → Eval live e x → Eval live (.scoped key e) x
  | unavailable : live key = false → Eval live (.scoped key e) unknown
  | call : live key = true → Eval live e x → Eval live (.invoke key e) (resumeCaller x)
  | missing : live key = false → Eval live (.invoke key e) unknown
  | stop : Eval live e x → Eval live (.returning e) (returning x)
  | left : Eval live a x → Eval live (.binary .either a b) x
  | right : Eval live b x → Eval live (.binary .either a b) x
  | skip : op ≠ .either → Eval live a x → next op x = none →
      Eval live (.binary op a b) x
  | cont : op ≠ .either → Eval live a x → next op x = some f → Eval live b y →
      Eval live (.binary op a b) (f y)

theorem covers {live e x} (h : Eval live e x) : x ∈ run live e := by
  induction h with
  | leaf h => exact h
  | selected h _ ih => simpa [run,h] using ih
  | unavailable h => simp [run,h]
  | call h _ ih =>
    simp only [run, h, ↓reduceIte]
    exact List.mem_map.mpr ⟨_,ih,rfl⟩
  | missing h => simp [run,h]
  | stop _ ih => exact List.mem_map.mpr ⟨_,ih,rfl⟩
  | left _ ih => exact List.mem_append_left _ ih
  | right _ ih => exact List.mem_append_right _ ih
  | @skip op a x b ne _ eq ih =>
    cases op <;> first | contradiction | exact List.mem_flatMap.mpr ⟨x,ih,by simp [eq]⟩
  | @cont op a x f b y ne _ eq _ i j =>
    cases op <;> first | contradiction | exact List.mem_flatMap.mpr ⟨x,i,by simp [eq]; exact ⟨y,j,rfl⟩⟩

def result : Exit → Option String
  | normal t | ret t => some t
  | _ => none

theorem normalReturn {live e x t} (h : Eval live e x) (ok : result x = some t) :
    t ∈ (run live e).filterMap result :=
  List.mem_filterMap.mpr ⟨x,covers h,ok⟩

def infer (live : String → Bool) (e : Expr) : Option (List String) :=
  let exits := run live e
  let types := (exits.filterMap result).eraseDups
  if exits.contains .unknown || types.isEmpty then none else some types

theorem emitted {live e x t ts} (h : Eval live e x) (ok : result x = some t)
    (out : infer live e = some ts) : t ∈ ts := by
  unfold infer at out
  simp only at out
  split at out
  · contradiction
  · cases out
    exact List.mem_eraseDups.mpr (normalReturn h ok)

-- A synchronous format block propagates a nonlocal return, unlike
-- a helper call. A setter expression ignores the writer's normal value.
theorem selectedReturn {live key e t} (ok : live key = true)
    (arm : Eval live e (.ret t)) :
    Eval live (.scoped key e) (.ret t) := .selected ok arm

theorem assigned {live rhs writer t u}
    (value : Eval live rhs (.normal t)) (done : Eval live writer (.normal u)) :
    Eval live (.binary .write rhs writer) (.normal t) := by
  exact .cont (by intro h; cases h) value (f := fun y => match y with
    | normal _ => normal t
    | _ => y) rfl done

-- Even an already registered format is not executed after the
-- collector exits its enclosing method.
theorem duringRegistration {live guardExpr arm t}
    (early : Eval live guardExpr (.ret t)) :
    Eval live (.binary .seq guardExpr arm) (.ret t) :=
  .skip (by intro h; cases h) early rfl

-- Discarded values can complete a prefix or raise, never supply the
-- returned type. A malformed IR that lets a marker escape fails closed.
def publicTypes (live : String → Bool) (e : Expr) : Option (List String) := do
  let ts ← infer live e
  if ts.contains "discarded" || ts.contains "ignored" then none else some ts

theorem checkedExit {live e x t ts} (h : Eval live e x) (ok : result x = some t)
    (out : publicTypes live e = some ts) :
    t ∈ ts ∧ "discarded" ∉ ts ∧ "ignored" ∉ ts := by
  unfold publicTypes at out
  cases eq : infer live e with
  | none => simp [eq] at out
  | some us =>
    simp [eq] at out
    obtain ⟨⟨hd,hi⟩,rfl⟩ := out
    exact ⟨emitted h ok eq,hd,hi⟩

theorem disabled {live : String → Bool} {key e} (off : live key = false) :
    publicTypes live (.scoped key e) = none := by
  simp [publicTypes,infer,run,off]

#print axioms checkedExit
#print axioms disabled
#print axioms duringRegistration
#print axioms selectedReturn
#print axioms assigned
#print axioms emitted
#print axioms normalReturn
end Exits

open Lean Exits
def main (args : List String) : IO Unit := do
  let file :: lost := args | throw (IO.userError "expected JSON")
  let data ← IO.ofExcept (Json.parse (← IO.FS.readFile file))
  let es ← IO.ofExcept (fromJson? (α := List Expr) data)
  let out := es.map (publicTypes (fun s => !lost.contains s))
  IO.println (toJson out).compress
