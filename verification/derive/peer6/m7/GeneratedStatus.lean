import Lean.Data.Json
namespace GeneratedStatus

inductive Rule where
  | save | bang | predicate | wrap (inner : Rule) | forward (inner : Rule)
  deriving Lean.FromJson

-- Before status assignment rollback leaves nil. After assignment the
-- wrapper may keep the assigned value. No persistent-state postcondition.
inductive Run : Rule → Option Bool → Prop
  | save : Run .save (some b)
  | bang : Run .bang (some true)
  | compare : Run .predicate (some b)
  | assigned : Run r v → Run (.wrap r) v
  | interrupted : Run (.wrap r) none
  | send : Run r v → Run (.forward r) v

structure Bound where
  canFail : Bool
  canOmit : Bool

def bound : Rule → Bound
  | .save | .predicate => ⟨true,false⟩
  | .bang => ⟨false,false⟩
  | .wrap r => { bound r with canOmit := true }
  | .forward r => bound r

def admits (b : Bound) : Option Bool → Prop
  | none => b.canOmit = true
  | some false => b.canFail = true
  | some true => True

theorem sound (r : Run e v) : admits (bound e) v := by
  induction r with
  | save | compare => rename_i b; cases b <;> simp [admits,bound]
  | bang => trivial
  | assigned prior ih =>
    rename_i e v
    cases v with
    | none => rfl
    | some b => cases b <;> exact ih
  | interrupted => rfl
  | send _ ih => exact ih

def rbs (b : Bound) :=
  (if b.canFail then "bool" else "true") ++ (if b.canOmit then "?" else "")

def denotes (s : String) (x : Option Bool) : Prop :=
  (s = "true" ∧ x = some true) ∨ (s = "bool" ∧ x ≠ none) ∨
  (s = "true?" ∧ x ≠ some false) ∨ s = "bool?"

theorem render (h : admits b x) : denotes (rbs b) x := by
  rcases b with ⟨a,c⟩
  cases a <;> cases c <;> rcases x with _ | (_|_) <;> simp_all [rbs,admits,denotes]

structure Cert where
  rule : Rule
  deps : List String
  active : List String
  returns : List String
  deriving Lean.FromJson

def check (c : Cert) :=
  !c.deps.isEmpty && c.deps.all c.active.contains && !c.returns.isEmpty &&
    c.returns.all (fun t => t == rbs (bound c.rule))

theorem checked (ok : check c = true) (arm : t ∈ c.returns) (normal : Run c.rule v) :
    (∀ d ∈ c.deps, d ∈ c.active) ∧ denotes t v := by
  simp only [check,Bool.and_eq_true] at ok
  refine ⟨fun d h => List.contains_iff_mem.mp (List.all_eq_true.mp ok.1.1.2 d h),?_⟩
  rw [beq_iff_eq.mp (List.all_eq_true.mp ok.2 t arm)]
  exact render (sound normal)

example : Run (.forward (.wrap (.wrap .bang))) none ∧ ¬ denotes "true" none :=
  ⟨.send (.assigned .interrupted),by simp [denotes]⟩
#print axioms checked
end GeneratedStatus

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let cases ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List GeneratedStatus.Cert))
  IO.println (Lean.toJson (cases.map GeneratedStatus.check)).compress
