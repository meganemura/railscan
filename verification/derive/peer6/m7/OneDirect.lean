import Association
open Association
namespace OneDirect
def ops : List Action := [.get,.put,.reload,.build,.create,.bang,.reset]

-- Only share the first six rules. Reset clears the target and returns nil.
inductive Step (c : String) : Val → Action → Val → Val → Prop
  | common (r : Run c old a out post) (h : a ≠ .reset) (allowed : a ∈ ops) :
      Step c old a out post
  | clear : Step c old .reset .missing .missing
  | fetch (db : accepts c .nullable v) : Step c old .get v v

def permits (c : String) : Action → Val → Prop
  | .reset, v => v = .missing
  | a, v => accepts c (result a) v

theorem preservation (pre : accepts c .nullable old) (r : Step c old a out post) :
    permits c a out ∧ accepts c .nullable post := by
  cases r with
  | common run h _ =>
    have p := normal pre run
    cases a <;> first | exact p | contradiction
  | clear => exact ⟨rfl,Or.inr rfl⟩
  | fetch db => exact ⟨db,db⟩

-- Permit external effects only if the cache invariant is restored.
inductive Trace (c : String) : Val → List (Action × Val) → Val → Prop
  | stop : Trace c v [] v
  | change (typed : accepts c .nullable next) (tail : Trace c next es last) :
      Trace c old es last
  | invoke (step : Step c old a out next) (tail : Trace c next es last) :
      Trace c old ((a,out)::es) last

theorem allReturns {es : List (Action × Val)} (pre : accepts c .nullable old)
    (r : Trace c old es last) :
    accepts c .nullable last ∧ ∀ e ∈ es, permits c e.1 e.2 := by
  induction r with
  | stop => exact ⟨pre,by simp⟩
  | change typed _ ih => exact ih typed
  | invoke step _ ih =>
    obtain ⟨ok,next⟩ := preservation pre step
    obtain ⟨final,rest⟩ := ih next
    refine ⟨final,fun e he => ?_⟩
    rcases List.mem_cons.mp he with rfl | tail
    · exact ok
    · exact rest e tail

#print axioms allReturns

def line (f : Fact) : Action → String
  | .reset => s!"  def reset_{f.name}: () -> nil\n"
  | a => render f a

def active (f : Fact) := ops.filter fun a =>
  f.binding == "Generated" && !f.blocked.contains (methodName f.name a)

theorem revoke (shadow : methodName f.name a ∈ f.blocked) : a ∉ active f := by
  simp [active,shadow]

end OneDirect
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "one.json")) >>= Lean.fromJson? (α := List Fact))
  let mut raw := ""
  for f in fs do
    let rows := (OneDirect.active f).map (OneDirect.line f)
    raw := raw ++ s!"class ::{f.owner}\n{String.join rows}end\n"
  IO.FS.writeFile (dir ++ "one.rbs") raw
