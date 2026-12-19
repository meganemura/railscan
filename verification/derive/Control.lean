import RubyEval
open RubyEval Sigfactory.SourceExits
namespace Control

-- A caller supplies the effects of opaque RHS expressions and predicate sends.
-- No purity or return type is required. Nonlocal transfers are outside this IR.
abbrev Oracle := Bytes → Heap → Outcome × Heap
inductive Flow where
  | finish (term : Term)
  | guardFalse (call : Bytes) (rest : Flow)
  | assign (key rhs : Bytes) (rest : Flow)

inductive Exit where
  | last (v : Value)
  | early (v : Value)
  | raised
  | unknown

def eval (o : Oracle) (e : Env) (h : Heap) : Flow → Exit × Heap
  | .finish t =>
    match run e h t with
    | (.normal v,h') => (.last v,h')
    | (.raised,h') => (.raised,h')
    | (.unknown,h') => (.unknown,h')
  | .guardFalse call rest =>
    match o call h with
    | (.normal v,h') => if truth v then eval o e h' rest else (.early (.boolean false),h')
    | (.raised,h') => (.raised,h')
    | (.unknown,h') => (.unknown,h')
  | .assign key rhs rest =>
    match o rhs h with
    | (.normal v,h') =>
      let next := (run { e with argument := v } h' (.set key (.atom .argument))).2
      eval o e next rest
    | (.raised,h') => (.raised,h')
    | (.unknown,h') => (.unknown,h')

theorem earlyStops {o : Oracle} {h post call v} (e : Env) (rest : Flow)
    (observed : o call h = (.normal v,post)) (falsy : truth v = false) :
    eval o e h (.guardFalse call rest) = (.early (.boolean false),post) := by
  simp [eval,observed,falsy]

theorem exceptionStops {o : Oracle} {h post rhs} (e : Env) (k : Bytes) (rest : Flow)
    (observed : o rhs h = (.raised,post)) :
    eval o e h (.assign k rhs rest) = (.raised,post) := by simp [eval,observed]

def normal : Exit → Option Value
  | .last v | .early v => some v
  | _ => none

def flag (b : Bool) : Term := .atom (if b then .yes else .no)
inductive BooleanBody : Flow → Prop where
  | plain (b) : BooleanBody (.finish (flag b))
  | store (k b) : BooleanBody (.finish (.set k (flag b)))
  | guardStep {t} (call) : BooleanBody t → BooleanBody (.guardFalse call t)
  | writeStep {t} (k rhs) : BooleanBody t → BooleanBody (.assign k rhs t)

theorem bound {t} (typed : BooleanBody t) (o : Oracle) (e : Env) (h : Heap) {v}
    (returned : normal (eval o e h t).1 = some v) : ∃ b, v = .boolean b := by
  induction typed generalizing h with
  | plain b | store _ b =>
    cases b <;> simp [eval,flag,run,Sigfactory.SourceExits.get,normal] at returned
    all_goals exact ⟨_,returned.symm⟩
  | guardStep call _ ih =>
    cases hv : o call h with
    | mk r post =>
      cases r <;> simp only [eval,hv] at returned <;> try contradiction
      split at returned
      · exact ih _ returned
      · exact ⟨false,(Option.some.inj returned).symm⟩
  | writeStep k rhs _ ih =>
    cases hv : o rhs h with
    | mk r post =>
      cases r <;> simp only [eval,hv] at returned <;> try contradiction
      exact ih _ returned

structure Line where
  key : String
  expr : String
  deriving Lean.FromJson

def line (l : Line) : Bytes :=
  bytes (if l.key.isEmpty then "    return false unless " ++ l.expr ++ "\n"
    else "    " ++ l.key ++ " = " ++ l.expr ++ "\n")

def lower (l : Line) (t : Flow) :=
  if l.key.isEmpty then Flow.guardFalse (bytes l.expr) t else Flow.assign (bytes l.key) (bytes l.expr) t

structure Plan where
  owner : String
  parent : String
  name : String
  lines : List Line
  blank : Bool
  store : Bool
  value : Bool
  bindings : Bool
  opaqueOK : Bool
  offset : Nat
  src : Bytes
  position : Nat
  deriving Lean.FromJson

def program (p : Plan) :=
  p.lines.foldr lower (.finish (if p.store then .set (bytes "@title_h1") (flag p.value) else flag p.value))

theorem typed (p : Plan) : BooleanBody (program p) := by
  unfold program
  induction p.lines with
  | nil =>
    simp only [List.foldr_nil]
    split
    · exact .store _ _
    · exact .plain _
  | cons x xs ih =>
    simp only [List.foldr_cons,lower]
    split
    · exact .guardStep _ ih
    · exact .writeStep _ _ ih

def sourceText (p : Plan) := bytes ("def " ++ p.name ++ "\n") ++ p.lines.flatMap line ++
    bytes ((if p.blank then "\n" else "") ++ "    " ++ (if p.store then "@title_h1 = " else "") ++ toString p.value ++ "\n  end\n")
def rbs (p : Plan) := bytes ("class " ++ p.owner ++ "\n  def " ++ p.name ++ ": () -> bool\nend\n")
def slice (bs : Bytes) (n len : Nat) := (bs.drop n).take len

def single (s : String) := !s.isEmpty && s.toList.all (fun c => c.toNat ≥ 32 && c.toNat < 127)
def ident (s : String) :=
  !s.isEmpty && s.toList.all (fun c => c.isAlphanum || c == '_')
def constantPath (s : String) :=
  (s.splitOn "::").all (fun part => ident part && part.toList.head?.any Char.isUpper)
def header (p : Plan) :=
  bytes ("class " ++ (p.owner.drop 2).toString ++ " < " ++ p.parent ++ "\n")
def anchored (p : Plan) : Bool :=
  p.owner.startsWith "::" && constantPath (p.owner.drop 2).toString && constantPath p.parent &&
  ident (p.name.dropSuffix "?").toString &&
  decide (slice p.src 0 (header p).length = header p) && decide (p.offset ≥ (header p).length + 2) &&
  decide (slice p.src (p.offset - 3) 3 = bytes "\n  ")

def supported (p : Plan) : Bool :=
  anchored p && p.bindings && (p.lines.isEmpty || p.opaqueOK) && single p.owner && single p.name && p.lines.all (fun l =>
    single l.expr && (l.key.isEmpty || (l.key.startsWith "@" && single l.key)))

def check (p : Plan) (sig : Bytes) : Bool :=
  supported p && decide (slice p.src p.offset (sourceText p).length = sourceText p) &&
  decide (slice sig p.position (rbs p).length = rbs p)

theorem ownerHeader {p sig} (ok : check p sig = true) :
    slice p.src 0 (header p).length = header p ∧
    slice p.src (p.offset - 3) 3 = bytes "\n  " := by
  simp only [check,supported,anchored,Bool.and_eq_true,decide_eq_true_eq] at ok
  have h := ok.1.1.1.1.1.1.1
  exact ⟨h.1.1.2,h.2⟩

theorem checked {p sig} (ok : check p sig = true) (o : Oracle) (e : Env) (h : Heap) {v}
    (returned : normal (eval o e h (program p)).1 = some v) :
    slice p.src p.offset (sourceText p).length = sourceText p ∧
    slice sig p.position (rbs p).length = rbs p ∧ ∃ b, v = .boolean b := by
  simp only [check,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ⟨ok.1.2,ok.2,bound (typed p) o e h returned⟩
#print axioms ownerHeader
#print axioms checked
end Control
open Lean Control
structure Input where
  sig : Bytes
  plans : List Plan
  deriving FromJson

def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "control")
  let x ← IO.ofExcept (fromJson? (α := Input) (← IO.ofExcept (Json.parse (← IO.FS.readFile file))))
  IO.println (toJson (x.plans.map fun p => Control.check p x.sig)).compress
