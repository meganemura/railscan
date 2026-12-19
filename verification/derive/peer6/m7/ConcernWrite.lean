import ConcernHosts
namespace ConcernWrite
open ConcernHosts

-- Return value of the generated Active Record writer, before reader casting.
inductive Normal {V : Type} (field : String) (old : Option String) (arg : V) : V → Prop
  | username (name : field = "username") : Normal field old arg arg
  | token (name : field = "token") (free : old = none) : Normal field old arg arg

theorem preserves {V : Type} {old : Option String} {arg out : V} (P : V → Prop)
    (input : P arg) (run : Normal f old arg out) : P out := by
  cases run <;> exact input

theorem guarded {V : Type} {old : String} {arg out : V} :
    ¬ Normal "token" (some old) arg out := by
  intro h
  cases h <;> contradiction

def declaration (h : Host) : Option String :=
  if h.field == "token" || h.field == "username" then
    some s!"class ::{h.owner}\n  def {h.field}=: [A] (A) -> A\nend\n"
  else none

#print axioms preserves
#print axioms guarded
-- No assumption that read-back equals the argument. A normal cast may
-- produce any nullable string. No raw writes in this trace.
inductive Writes (f : String) (cast : V → Option String) :
    Option String → List (V × V) → Option String → Prop
  | done : Writes f cast x [] x
  | step : Normal f old arg out →
      Writes f cast (cast arg) rest last →
      Writes f cast old ((arg,out)::rest) last

theorem sequence {h : Host} {V : Type} {events : List (V × V)} {cast : V → Option String}
    (P : V → Prop) (run : Writes h.field cast old events last)
    (inputs : ∀ pair ∈ events, P pair.1) :
    (∀ pair ∈ events, P pair.2) ∧ denotes (emit h .openState) last := by
  induction run with
  | done => simp [denotes, emit, strong]
  | step first _ ih =>
    simp only [List.forall_mem_cons] at inputs ⊢
    exact ⟨⟨preserves P inputs.1 first, (ih inputs.2).1⟩, (ih inputs.2).2⟩

theorem stable {cast : V → Option String} (run : Writes "token" cast (some s) events last) :
    events = [] ∧ last = some s := by
  cases run with
  | done => simp
  | step first _ => exact False.elim (guarded first)

#print axioms sequence
#print axioms stable
end ConcernWrite

def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let hs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "hosts.json")) >>= Lean.fromJson? (α := List ConcernHosts.Host))
  let some rows := hs.mapM ConcernWrite.declaration | throw (IO.userError "field")
  IO.FS.writeFile (dir ++ "writes.rbs") (String.join rows)
