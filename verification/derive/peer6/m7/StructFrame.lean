import Lean.Data.Json
open Lean
namespace StructFrame

structure Row where
  fields : List String
  supplied : List String
  required : List String
  readers : List String
  deriving FromJson

def check (r : Row) :=
  !r.fields.isEmpty && decide r.fields.Nodup && r.fields.length == r.required.length &&
  r.supplied == r.required && r.required == r.readers && !r.required.contains "untyped"

-- Field storage after ordinary positional Struct initialization.
variable {V : Type} (fits : String → V → Prop)
def Good (ts : List String) (vs : List V) :=
  ts.length = vs.length ∧ ∀ (i : Nat) t, ts[i]? = some t → ∃ v, vs[i]? = some v ∧ fits t v

def read (nilValue : V) (vs : List V) (i : Nat) := vs[i]?.getD nilValue

theorem initialized (ok : check r = true) (args : Good fits r.supplied vs)
    (stable : state = vs) (nilValue : V) (slot : r.readers[i]? = some t) :
    fits t (read nilValue state i) := by
  simp only [check,Bool.and_eq_true,beq_iff_eq] at ok
  rw [← ok.1.2,← ok.1.1.2] at slot
  obtain ⟨v,hv,h⟩ := args.2 i t slot
  simpa [read,stable,hv] using h

theorem omitted (reject : ¬ fits t nilValue) (absent : vs[i]? = none) :
    ¬ fits t (read nilValue vs i) := by
  simpa [read,absent] using reject

theorem writeField (good : Good fits ts vs) (slot : ts[i]? = some t)
    (valid : fits t v) : Good fits ts (vs.set i v) := by
  refine ⟨by simpa using good.1,?_⟩
  intro j s hj
  obtain ⟨w,hw,fw⟩ := good.2 j s hj
  by_cases eq : i = j
  · subst j
    rw [slot] at hj
    cases hj
    exact ⟨v,by simp [show i < vs.length from List.getElem?_eq_some_iff.mp hw |>.choose],valid⟩
  · exact ⟨w,by simp [eq,hw],fw⟩
#print axioms initialized
#print axioms omitted
#print axioms writeField
inductive Changes (ts : List String) : List V → List V → Prop where
  | initial : Changes ts vs vs
  | assign (past : Changes ts vs ws) (slot : ts[i]? = some t)
      (valid : fits t v) : Changes ts vs (ws.set i v)

theorem afterWrites (ok : check r = true) (args : Good fits r.supplied vs)
    (writes : Changes fits r.supplied vs state) (nilValue : V)
    (slot : r.readers[i]? = some t) : fits t (read nilValue state i) := by
  have final : Good fits r.supplied state := by
    induction writes with
    | initial => exact args
    | assign _ position valid ih => exact writeField fits ih position valid
  exact initialized fits ok final rfl nilValue slot
#print axioms afterWrites
end StructFrame

def main (args : List String) : IO Unit := do
  let .ok rows := Json.parse (← IO.FS.readFile args.head!) >>= fromJson? (α := List StructFrame.Row)
    | throw (IO.userError "bad rows")
  IO.println (toJson (rows.map StructFrame.check)).compress
