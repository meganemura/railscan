import Lean.Data.Json
namespace RedirectChain

structure Method where
  owner : String
  selector : String
  token : String
  hidden : Bool
  deriving Lean.FromJson, DecidableEq

structure Snapshot where
  outer : List Method
  inner : List Method
  deriving Lean.FromJson, DecidableEq

def instrumentation : Method := ⟨"Instrumentation","redirect_to",
  "9741084bb31674d16b7d11ba4c01a432e0a94023060d4da7198d9bcc48442d63",false⟩
def flash : Method := ⟨"Flash","redirect_to",
  "99d48cd074ce311d69cccd43bcc061cefcf07b8303a5ccdc2cdb041779d0bbdc",true⟩
def redirect : Method := ⟨"Redirecting","redirect_to",
  "7bb210aba3cd9ac6ac5af9d7411c337800873cb117674149e68474127d18bd55",false⟩
def extract : Method := ⟨"Redirecting","_extract_redirect_to_status",
  "35fd787d65412e8f06e82e7d76cae12eab2cc364ada79a71299c7aa4becfb43e",true⟩

def required : Snapshot := ⟨[instrumentation,flash,redirect],[extract]⟩

def check (s : Snapshot) := decide (s = required)

-- Each modeled outer call returns its nested result. In the final
-- assignment Ruby returns the RHS even if the writer returns nil.
variable {State V : Type}
inductive Return (invoke : List Method → State → V → State → Prop)
    (write : State → V → V → State → Prop) (inner : List Method) :
    List Method → State → V → State → Prop where
  | assign : invoke inner s v u → write u v ignored t → Return invoke write inner [redirect] s v t
  | wrap : (m = instrumentation ∨ m = flash) →
      Return invoke write inner tail s v t → Return invoke write inner (m::tail) before v afterState

theorem origin (run : Return invoke write i ms s v t) :
    ∃ a b, invoke i a v b := by
  induction run with
  | assign get _ => exact ⟨_,_,get⟩
  | wrap _ _ ih => exact ih

theorem sound (ok : check snap = true)
    (integer : V → Prop)
    (contract : ∀ (a b : State) v, invoke [extract] a v b → integer v)
    (run : Return invoke write snap.inner snap.outer s v t) : integer v := by
  have eq : snap = required := of_decide_eq_true ok
  subst snap
  obtain ⟨a,b,h⟩ := origin run
  exact contract a b v h

-- Two intentionally insufficient comparisons.
def byOwner (s : Snapshot) :=
  s.outer == required.outer && s.inner.all fun m => (required.outer.map Method.owner).contains m.owner
def byName (s : Snapshot) :=
  s.outer == required.outer && s.inner.map (fun m => (m.owner,m.selector)) ==
    required.inner.map (fun m => (m.owner,m.selector))
#print axioms sound
inductive Result where
  | number
  | text
  deriving DecidableEq

def shadow : Snapshot :=
  {required with inner := [{extract with owner := "Instrumentation",token := "other"},extract]}
def replaced : Snapshot :=
  {required with inner := [{extract with token := "other"}]}

def invokeStatus (i : List Method) (_ : Unit) (v : Result) (_ : Unit) :=
  v = if i = [extract] then Result.number else Result.text

theorem baseline (a b : Unit) (v : Result) (h : invokeStatus [extract] a v b) :
    v = .number := by simpa [invokeStatus] using h

theorem textResult (s : Snapshot) (outer : s.outer = required.outer)
    (different : s.inner ≠ [extract]) :
    Return invokeStatus (fun _ _ _ _ => True) s.inner s.outer () .text () := by
  rw [outer]
  apply Return.wrap (Or.inl rfl) (s := ()) (t := ())
  apply Return.wrap (Or.inr rfl) (s := ()) (t := ())
  exact .assign (u := ()) (ignored := .number) (by simp [invokeStatus,different]) trivial

example : byOwner shadow = true ∧ check shadow = false ∧
    Return invokeStatus (fun _ _ _ _ => True) shadow.inner shadow.outer () .text () :=
  ⟨by decide, by decide, textResult _ rfl (by decide)⟩
example : byName replaced = true ∧ check replaced = false ∧
    Return invokeStatus (fun _ _ _ _ => True) replaced.inner replaced.outer () .text () :=
  ⟨by decide, by decide, textResult _ rfl (by decide)⟩
end RedirectChain
open RedirectChain

def main (args : List String) : IO Unit := do
  let xs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Snapshot))
  unless xs.map check == [true,false,false] && xs.map byOwner == [true,true,true] &&
      xs.map byName == [true,false,true] do throw (IO.userError "chain mismatch")
  IO.println (xs.map check)
