import Lean
namespace Association
structure Fact where
  owner : String
  target : String
  name : String
  key : String
  binding : String
  blocked : List String
  deriving Lean.FromJson

inductive Action where
  | get | put | reload | build | create | bang | reset | changed | previous

inductive Ty where
  | record | nullable | negative | boolean | maybeBool

inductive Val where
  | missing | object (name : String) | negative | positive | other

def accepts (c : String) : Ty → Val → Prop
  | .record, v => v = .object c
  | .nullable, v => v = .object c ∨ v = .missing
  | .negative, v => v = .negative

  | .boolean, v => v = .positive ∨ v = .negative
  | .maybeBool, v => v = .positive ∨ v = .negative ∨ v = .missing

def dirty (fkChanged hasKey : Bool) (fresh : Option Bool) : Val :=
  if fkChanged then .positive else if hasKey then .negative else
  match fresh with
  | none => .missing
  | some true => .positive
  | some false => .negative

theorem dirtyBound : accepts c .maybeBool (dirty a b o) := by
  cases a <;> cases b <;> cases o <;> simp [dirty,accepts] <;> split <;> simp

def result : Action → Ty
  | .get | .put | .reload => .nullable
  | .changed => .maybeBool
  | .previous => .boolean
  | .reset => .negative
  | _ => .record

def showTy (f : Fact) : Ty → String
  | .record => "::" ++ f.target
  | .nullable => "::" ++ f.target ++ "?"
  | .boolean => "bool"
  | .maybeBool => "bool?"
  | .negative => "false"

def methodName (n : String) : Action → String
  | .get => n
  | .put => n ++ "="
  | .reload => "reload_" ++ n
  | .build => "build_" ++ n
  | .create => "create_" ++ n
  | .bang => "create_" ++ n ++ "!"
  | .changed => n ++ "_changed?"
  | .previous => n ++ "_previously_changed?"
  | .reset => "reset_" ++ n

def render (f : Fact) (a : Action) :=
  let input := match a with | .put => showTy f .nullable | _ => ""
  s!"  def {methodName f.name a}: ({input}) -> {showTy f (result a)}\n"

-- Cache and database slots are indexed by a single resolved association.
inductive Run (c : String) : Val → Action → Val → Val → Prop
  | previous (b : Bool) : Run c old .previous (if b then .positive else .negative) old
  | changed (a b : Bool) (o : Option Bool) : Run c old .changed (dirty a b o) old
  | cached : Run c old .get old old
  | read (typed : accepts c .nullable v) : Run c old .reload v v
  | put (input : accepts c .nullable v) : Run c old .put v v
  | build : Run c old .build (.object c) (.object c)
  | create : Run c old .create (.object c) (.object c)
  | bang : Run c old .bang (.object c) (.object c)
  | reset : Run c old .reset .negative .missing

theorem normal (pre : accepts c .nullable old) (r : Run c old a out post) :
    accepts c (result a) out ∧ accepts c .nullable post := by
  cases r with
  | changed => exact ⟨dirtyBound,pre⟩
  | previous b => cases b <;> simp_all [accepts,result]
  | _ => simp_all [accepts,result]

inductive Trace (c : String) : Val → List (Action × Val) → Val → Prop
  | done : Trace c v [] v
  | step : Run c old a v mid → Trace c mid rest last → Trace c old ((a,v)::rest) last

theorem sequence {events : List (Action × Val)} (pre : accepts c .nullable old)
    (run : Trace c old events last) :
    ∀ p ∈ events, accepts c (result p.1) p.2 := by
  induction run with
  | done => simp
  | step first _ ih =>
    obtain ⟨out,next⟩ := normal pre first
    exact List.forall_mem_cons.mpr ⟨out,ih next⟩

def ops : List Action := [.get,.put,.reload,.build,.create,.bang,.reset,.changed,.previous]
def available (f : Fact) :=
  ops.filter fun a => !f.blocked.contains (methodName f.name a)

theorem revoke (shadow : methodName f.name a ∈ f.blocked) : a ∉ available f := by
  simp [available,shadow]

theorem retained (h : a ∈ available f)
    (other : methodName f.name a ≠ name) :
    a ∈ available {f with blocked := name :: f.blocked} := by
  simp [available,other] at *
  exact h

def emit (f : Fact) : Option String :=
  if f.binding == f.owner ++ "::GeneratedAssociationMethods" && f.key != "" then
    some (s!"class ::{f.owner}\n" ++ String.join ((available f).map (render f)) ++ "end\n")
  else none
#print axioms sequence
#print axioms revoke
#print axioms retained

-- Slot identity is supplied by the caller. Any number of slots may
-- change during an operation. Each changed slot needs a new certificate.
abbrev State := Nat → Val
def coherent (targets : Nat → String) (s : State) :=
  ∀ i, accepts (targets i) .nullable (s i)

structure Event where
  slot : Nat
  action : Action
  value : Val

inductive History (targets : Nat → String) : State → List Event → State → Prop
  | done : History targets s [] s
  | step (e : Event) (localRun : Run (targets e.slot) (s e.slot) e.action e.value (t e.slot))
      (effects : ∀ i, i ≠ e.slot → s i ≠ t i → accepts (targets i) .nullable (t i))
      (later : History targets t rest last) : History targets s (e::rest) last

theorem compose {events : List Event} (h : coherent targets s)
    (steps : History targets s events last) :
    coherent targets last ∧
    ∀ e ∈ events, accepts (targets e.slot) (result e.action) e.value := by
  induction steps with
  | done => exact ⟨h,by simp⟩
  | @step s t rest last e localRun effects later ih =>
    obtain ⟨out,post⟩ := normal (h _) localRun
    have fresh : coherent targets t := by
      intro i
      by_cases eq : i = e.slot
      · subst i; exact post
      by_cases same : s i = t i
      · rw [← same]; exact h i
      exact effects i eq same
    obtain ⟨final,tail⟩ := ih fresh
    exact ⟨final,List.forall_mem_cons.mpr ⟨out,tail⟩⟩

#print axioms compose
end Association
open Association
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let fs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "assoc.json")) >>= Lean.fromJson? (α := List Fact))
  let mut raw := ""
  for (f,i) in fs.zipIdx do
    let some row := emit f | throw (IO.userError f.name)
    unless (emit {f with binding := "Override"}).isNone do throw (IO.userError "override")
    for (a,j) in (available f).zipIdx do
      let changed := {f with blocked := methodName f.name a :: f.blocked}
      let some delta := emit changed | throw (IO.userError "delta")
      IO.FS.writeFile (dir ++ s!"loss-{i}-{j}.rbs") delta
    raw := raw ++ row
  IO.FS.writeFile (dir ++ "assoc.rbs") raw
