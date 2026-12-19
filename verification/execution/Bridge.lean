import RubyEval
open Lean RubyEval Sigfactory.SourceExits

namespace ReaderBridge
inductive Code where
  | read | arg | yes | no | null | fail
  | put (value : Code)
  | both (lhs rhs : Code)
  | either (lhs rhs : Code)
  | safe (recv : Code)
  | choose (test yes no : Code)
  deriving FromJson, ToJson

def render : Code → String
  | .safe x => "(" ++ render x ++ "&.nil?)"
  | .choose t a b => "(" ++ render t ++ " ? " ++ render a ++ " : " ++ render b ++ ")"
  | .read => "record"
  | .arg => "x"
  | .yes => "true"
  | .no => "false"
  | .null => "nil"
  | .fail => "raise()"
  | .put v => "(@record = " ++ render v ++ ")"
  | .both l r => "(" ++ render l ++ " && " ++ render r ++ ")"
  | .either l r => "(" ++ render l ++ " || " ++ render r ++ ")"

def program (c : Code) :=
  bytes ("class Box\n  attr_reader :record\n  def run(x) = " ++ render c ++ "\nend\n")

def lower : Code → RubyEval.Term
  | .safe x => .safeNil (lower x)
  | .choose t a b => .branch (lower t) (lower a) (lower b)
  | .read => .atom (.field key)
  | .arg => .atom .argument
  | .yes => .atom .yes
  | .no => .atom .no
  | .null => .atom .noneValue
  | .fail => .raiseError
  | .put v => .set key (lower v)
  | .both l r => .short false (lower l) (lower r)
  | .either l r => .short true (lower l) (lower r)

def checked (src : Bytes) (c : Code) : Option RubyEval.Term :=
  if src = program c then some (lower c) else none

theorem correspondence {src c t} (ok : checked src c = some t) :
    src = program c ∧ t = lower c := by
  simp [checked] at ok
  exact ⟨ok.1,ok.2.symm⟩

theorem proceed {e h l v mid stop} (r : RubyEval.Term)
    (left : run e h l = (.normal v,mid)) (go : truth v ≠ stop) :
    run e h (.short stop l r) = run e mid r := by simp [run,left,go]

theorem writeThenRaise (e : Env) (h : Heap) (live : truth e.argument = true) :
    run e h (lower (.both (.put .arg) .fail)) =
      (.raised,fun obj k => if obj = e.self ∧ k = key then some e.argument else h obj k) := by
  simp [lower,run,Sigfactory.SourceExits.get,frame,live]

theorem safeFalse (e h) :
    run e h (lower (.safe .no)) = (.normal (.boolean false),h) := by rfl

theorem chosen {e h test v mid} (yes no : RubyEval.Term)
    (cond : run e h test = (.normal v,mid)) :
    run e h (.branch test yes no) = run e mid (if truth v then yes else no) := by
  cases hv : truth v <;> simp [run,cond,hv]

theorem known (e : Env) (h : Heap) (c : Code) :
    (run e h (lower c)).1 ≠ .unknown := by
  induction c generalizing h with
  | read | arg | yes | no | null | fail => simp [lower,run]
  | put x ih =>
    have ok := ih h
    cases hx : run e h (lower x) with
    | mk o post => cases o <;> simp_all [lower,run]
  | safe x ih =>
    have ok := ih h
    cases hx : run e h (lower x) with
    | mk o post =>
      cases o with
      | normal v => cases v <;> simp [lower,run,hx]
      | _ => simp_all [lower,run]
  | both l r il ir | either l r il ir =>
    have ok := il h
    cases hx : run e h (lower l) with
    | mk o post =>
      cases o <;> simp_all [lower,run]
      split <;> simp [ir]
  | choose t a b it ia ib =>
    have ok := it h
    cases hx : run e h (lower t) with
    | mk o post =>
      cases o <;> simp_all [lower,run]
      split <;> simp [ia,ib]

namespace Writer
structure Site where
  direct : Bool
  fails : Bool
  offset : Nat
  deriving FromJson

def header (fails : Bool) :=
  "class Box\n  attr_reader :record\n  def record=(v)\n    @record = v\n    " ++
  (if fails then "raise()" else "false") ++ "\n  end\n  def run(x) = "

def start (s : Site) := header s.fails ++ (if s.direct then "self." else "")

def source (s : Site) (c : Code) :=
  bytes (start s ++ (if s.direct then "record = " ++ render c
    else "public_send(:record=, " ++ render c ++ ")") ++ "\nend\n")

def term (s : Site) (c : Code) : RubyEval.Term :=
  .writer s.direct (lower c) (.sequence (.set key (.atom .argument))
    (if s.fails then .raiseError else .atom .no))

def checkSite (src : Bytes) (s : Site) (c : Code) :=
  if src = source s c ∧ s.offset = (bytes (start s)).length then some (term s c) else none

theorem boundSite {src s c t} (ok : checkSite src s c = some t) :
    src = source s c ∧ s.offset = (bytes (start s)).length ∧ t = term s c := by
  simp [checkSite] at ok
  exact ⟨ok.1.1,ok.1.2,ok.2.symm⟩

theorem result {e h c v mid} (s : Site)
    (rhs : run e h (lower c) = (.normal v,mid)) :
    run e h (term s c) =
      (if s.fails then .raised else .normal (if s.direct then v else .boolean false),
       fun obj k => if obj = e.self ∧ k = key then some v else mid obj k) := by
  cases hf : s.fails <;> cases hd : s.direct <;>
    simp [term,run,rhs,hf,hd,Sigfactory.SourceExits.get,frame]

theorem rhsRaised {e h c mid} (s : Site)
    (rhs : run e h (lower c) = (.raised,mid)) :
    run e h (term s c) = (.raised,mid) := by simp [term,run,rhs]
end Writer

structure Request where
  src : Bytes
  code : Code
  site : Option Writer.Site := none
  deriving FromJson

def tag : Value → String
  | .nilValue => "nil"
  | .boolean b => toString b
  | .object n => "id" ++ toString n

def probe (t : RubyEval.Term) (x : Option Value) : Except String (List String) := do
  let (o,h) := run ⟨10,.object 2⟩ (fun obj k => if obj = 10 ∧ k = key then x else none) t
  let after := ((h 10 key).map tag).getD "unset"
  match o with
  | .normal v => return [tag v,after]
  | .raised => return ["RuntimeError",after]
  | .unknown => throw "unsupported"

def answer (q : Request) : Except String Json := do
  let candidate := match q.site with
    | none => checked q.src q.code
    | some s => Writer.checkSite q.src s q.code
  let some t := candidate | throw "source mismatch"
  let inputs := [none,some Value.nilValue,some (.boolean false),some (.boolean true),
    some (.object 0),some (.object 1)]
  return toJson (← inputs.mapM (probe t))
end ReaderBridge

def main : IO Unit := do
  let stdin ← IO.getStdin
  repeat
    let line ← stdin.getLine
    if line.isEmpty then break
    let result := Json.parse line >>= fromJson? >>= ReaderBridge.answer
    match result with
    | .ok j => IO.println j.compress
    | .error _ => IO.println "null"
