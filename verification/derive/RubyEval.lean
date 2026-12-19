import SourceExits
import Lean.Data.Json
open Sigfactory.SourceExits
namespace RubyEval

-- Object identifiers preserve operands. Tests allocate 0 for zero, 1 for "".
abbrev Heap := Nat → Bytes → Option Value
structure Env where
  self : Nat
  argument : Value

def frame (e : Env) (h : Heap) : Frame :=
  ⟨.object e.self,e.argument,fun k => (h e.self k).getD .nilValue⟩

inductive Term where
  | atom (a : Origin)
  | short (stop : Bool) (lhs rhs : Term)
  | set (key : Bytes) (body : Term)
  | raiseError
  | unsupported

inductive Outcome where
  | normal (v : Value)
  | raised
  | unknown

def run (e : Env) (h : Heap) : Term → Outcome × Heap
  | .atom a => (.normal (get (frame e h) a),h)
  | .raiseError => (.raised,h)
  | .unsupported => (.unknown,h)
  | .set key body =>
    match run e h body with
    | (.normal v,h') => (.normal v,fun obj k =>
        if obj = e.self ∧ k = key then some v else h' obj k)
    | other => other
  | .short stop lhs rhs =>
    match run e h lhs with
    | (.normal v,h') => if truth v = stop then (.normal v,h') else run e h' rhs
    | other => other

def Allows (e : Env) (h : Heap) (t : Term) (o : Outcome) (post : Heap) :=
  run e h t = (o,post) ∧ o ≠ .unknown

theorem reuse (e h stop a b) :
    ∃ v, run e h (.short stop (.atom a) (.atom b)) = (.normal v,h) ∧
      Runs (frame e h) (.short stop a b) v := by
  by_cases eq : truth (get (frame e h) a) = stop
  · exact ⟨_,by simp [run,eq],.skip eq⟩
  · exact ⟨_,by simp [run,eq],.next eq⟩

theorem shortCircuit {e h lhs v h' stop} (rhs : Term)
    (left : run e h lhs = (.normal v,h')) (eq : truth v = stop) :
    run e h (.short stop lhs rhs) = (.normal v,h') := by simp [run,left,eq]

theorem unset {e : Env} {h : Heap} {k} (absent : h e.self k = none) :
    run e h (.atom (.field k)) = (.normal .nilValue,h) := by
  simp [run,Sigfactory.SourceExits.get,frame,absent]

theorem aliasRead {e other : Env} {h h' : Heap} {k v t}
    (same : other.self = e.self)
    (write : run e h (.set k t) = (.normal v,h')) :
    run other h' (.atom (.field k)) = (.normal v,h') := by
  cases hv : run e h t with
  | mk o post =>
    cases o <;> simp [run,hv] at write
    obtain ⟨rfl,rfl⟩ := write
    simp [run,Sigfactory.SourceExits.get,frame,same]

def bytes (s : String) := s.toUTF8.data.toList.map UInt8.toNat
def key := bytes "@record"

-- Restricted identifiers avoid keywords, interpolation, escapes and name collisions.
def valid (field : Bytes) := field == bytes "record" ||
  (field.take 7 == bytes "record_" && field.length > 7 && field.length ≤ 40 &&
    (field.drop 7).all (fun n => decide (97 ≤ n ∧ n ≤ 122)))

def source (field : Bytes) := bytes "class DiscountNotice\n  attr_reader :" ++ field ++
  bytes ", :context\n  def copy = " ++ field ++ bytes "\nend\n"
def signature (field : Bytes) := bytes "class DiscountNotice\n  attr_reader " ++ field ++
  bytes ": ::Coupon?\n  def copy: () -> ::Coupon?\nend\n"
def parse (field src : Bytes) : Option Term :=
  if valid field && src == source field then some (.atom (.field (64 :: field))) else none
def check (field src sig : Bytes) (dispatch fieldBound : Bool) : Bool :=
  (parse field src).isSome && sig == signature field && dispatch && fieldBound

def nullable (coupon : Nat → Prop) : Value → Prop
  | .nilValue => True
  | .object n => coupon n
  | .boolean _ => False

theorem readerSound {field src sig d b} {e : Env} {h : Heap} {t v post} {coupon : Nat → Prop}
    (ok : check field src sig d b = true) (parsed : parse field src = some t)
    (bound : ∀ x, h e.self (64 :: field) = some x → nullable coupon x)
    (normal : Allows e h t (.normal v) post) :
    sig = signature field ∧ d = true ∧ b = true ∧ nullable coupon v ∧ post = h := by
  simp [check] at ok
  refine ⟨ok.1.1.2,ok.1.2,ok.2,?_⟩
  unfold parse at parsed
  split at parsed <;> simp at parsed
  subst t
  have eq := normal.1
  simp [run,Sigfactory.SourceExits.get,frame] at eq
  obtain ⟨rfl,rfl⟩ := eq
  cases hx : h e.self (64 :: field) with
  | none => trivial
  | some x => exact ⟨bound x hx,rfl⟩

theorem original {field src sig d b} (ok : check field src sig d b = true) :
    valid field = true ∧ src = source field ∧ sig = signature field := by
  simp [check,parse] at ok
  exact ⟨ok.1.1.1.1,ok.1.1.1.2,ok.1.1.2⟩
end RubyEval

namespace RubyEval
open Lean
structure Request where
  protocol : String
  id : Nat
  field : Bytes
  src : Bytes
  sig : Bytes
  dispatch : Bool
  fieldBound : Bool
  op : String
  input : String
  observed : String
  after : String
  deriving FromJson

def label : Value → String
  | .nilValue => "nil"
  | .boolean b => if b then "true" else "false"
  | .object 0 => "zero"
  | .object 1 => "empty"
  | .object 2 => "coupon"
  | .object _ => "unknown"

def classify (q : Request) : Bool := Id.run do
  if q.op == "certificate" then return check q.field q.src q.sig q.dispatch q.fieldBound
  let x : Option Value ← match q.input with
    | "unset" => pure none
    | "nil" => pure (some .nilValue)
    | "true" => pure (some (.boolean true))
    | "false" => pure (some (.boolean false))
    | "zero" => pure (some (.object 0))
    | "empty" => pure (some (.object 1))
    | "coupon" => pure (some (.object 2))
    | _ => return false
  let read := Term.atom (.field key)
  let write := Term.set key (.atom .argument)
  let expr ← match q.op with
    | "read" => pure read
    | "and" => pure (Term.short false read write)
    | "or" => pure (Term.short true read write)
    | "raise" => pure (Term.short false read .raiseError)
    | "unsupported" => pure Term.unsupported
    | _ => return false
  let (o,h) := run ⟨0,.object 2⟩ (fun _ _ => x) expr
  let post := ((h 0 key).map label).getD "unset"
  return post == q.after && match o with
    | .normal v => label v == q.observed
    | .raised => q.observed == "RuntimeError"
    | .unknown => false

def answer (q : Request) (idx : Nat) : IO Json := do
  unless q.protocol == "ruby-eval/1" && q.id == idx do throw (IO.userError "protocol/id")
  return Json.mkObj [("protocol",toJson q.protocol),("id",toJson q.id),("ok",toJson (classify q))]
end RubyEval

open Lean RubyEval
def main (args : List String) : IO Unit := do
  let [path] := args | throw (IO.userError "file or -")
  if path == "-" then
    let stdin ← IO.getStdin
    let stdout ← IO.getStdout
    let mut idx := 0
    repeat
      let line ← stdin.getLine
      if line.isEmpty then break
      let q ← IO.ofExcept (fromJson? (← IO.ofExcept (Json.parse line)))
      stdout.putStrLn (← answer q idx).compress
      stdout.flush
      idx := idx + 1
  else
    let qs ← IO.ofExcept (fromJson? (α := List Request) (← IO.ofExcept (Json.parse (← IO.FS.readFile path))))
    IO.println (toJson (← qs.zipIdx.mapM fun (q,i) => answer q i)).compress
