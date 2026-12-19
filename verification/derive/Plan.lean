import Lean.Data.Json

namespace Derive

-- One path for a method slot. The initial type comes from a public
-- API postcondition, a boot fact or a required input of a callee.
structure Model where
  name : String
  capabilities : List String
  deriving Lean.FromJson

def satisfies (wanted : List String) (m : Model) :=
  wanted.all (m.capabilities.contains ·)

def candidates (catalog : List Model) (wanted : List String) :=
  (catalog.filter (satisfies wanted)).map Model.name

-- Inverse image of an entire conjunction of receiver requirements.
-- This is an input contract over the supplied model universe.
theorem coverage {catalog wanted name} :
    name ∈ candidates catalog wanted ↔
      ∃ m ∈ catalog, (∀ k ∈ wanted, k ∈ m.capabilities) ∧ m.name = name := by
  simp [candidates, satisfies, List.all_eq_true, and_assoc]

structure Plan where
  id : String
  rule : String
  fact : String
  models : List Model
  wanted : List String
  via : List String
  deps : List String
  needs : List String
  deriving Lean.FromJson

def initial (p : Plan) : Option String :=
  match p.rule with
  | "receiverSet" =>
    let names := candidates p.models p.wanted
    if names.isEmpty || p.wanted.isEmpty then none else
    some ("(" ++ String.intercalate " | " names ++ ")")
  | "column" | "associationTarget" | "constructor" | "input"
  | "literal" | "constant" | "argument" | "typeMember" =>
    if p.fact.isEmpty || p.fact.contains "untyped" then none else some p.fact
  | "interpolation" | "format" | "join" | "stringConversion" | "route"
  | "humanName" | "link" | "stringCast" => some "::String"
  | "integerConversion" | "hash" | "count" | "integerProduct" => some "::Integer"
  | "predicate" | "comparison" | "exists" => some "bool"
  | "nilSuper" => some "nil"
  | "pair" => some "[X?, Y?]"
  | "kernelGuard" => some "::Kernel"
  | "streamExecutor" => some "::Concurrent::ThreadPoolExecutor"
  | "optionalAdjust" => some "(::Numeric) -> A"
  | "adjusted" => some "(::Numeric | A)"
  | "timeShift" => some "::Time"
  | "errors" => some "::Array[::String]"
  | _ => none

def step (t op : String) : Option String :=
  match op with
  | "array" => some ("::Array[" ++ t ++ "]")
  | "nullable" => some ("(" ++ t ++ " | nil)")
  | "relation" => some (t ++ "::ActiveRecord_Relation")
  | "sumCast" => some ("(" ++ t ++ " | 0)")
  | "lastAssignment" | "forward" | "normal" | "same" => some t
  | _ => none

def infer (t : String) : List String → Option String
  | [] => some t
  | op :: ops => (step t op).bind fun u => infer u ops

def derive (available : String → Bool) (p : Plan) : Option String := do
  guard (!p.deps.isEmpty && p.deps.all available)
  let t ← initial p
  infer t p.via

-- Membership of an argument in the selected input domain and
-- membership of a normal result are separate interpretations of Has.
-- Flow is the concrete chain represented by the certificate.
variable {V : Type}
inductive Flow (fires : V → String → V → Prop) : V → List String → V → Prop where
  | done : Flow fires v [] v
  | more : fires x op y → Flow fires y rest z → Flow fires x (op::rest) z

theorem transfer (has : V → String → Prop) (fires : V → String → V → Prop)
    (rule : ∀ x op y a b, fires x op y → has x a → step a op = some b → has y b)
    {x z ops} (path : Flow fires x ops z) :
    ∀ a b, has x a → infer a ops = some b → has z b := by
  induction path with
  | done =>
    intro a b h eq
    simp [infer] at eq
    exact eq ▸ h
  | more edge _ ih =>
    intro a b h eq
    simp only [infer, Option.bind_eq_some_iff] at eq
    obtain ⟨u,first,last⟩ := eq
    exact ih u b (rule _ _ _ _ _ edge h first) last

theorem sound (has : V → String → Prop) (fires : V → String → V → Prop)
    (rule : ∀ x op y a b, fires x op y → has x a → step a op = some b → has y b)
    {p live x z out} (path : Flow fires x p.via z)
    (api : ∀ t, (∀ d ∈ p.deps, live d = true) → initial p = some t → has x t)
    (ok : derive live p = some out) :
    (∀ d ∈ p.deps, live d = true) ∧ has z out := by
  by_cases valid : (!p.deps.isEmpty && p.deps.all live) = true
  · have deps := List.all_eq_true.mp (Bool.and_eq_true_iff.mp valid).2
    unfold derive at ok
    rw [valid] at ok
    change (initial p).bind (fun t => infer t p.via) = some out at ok
    obtain ⟨t,first,last⟩ := Option.bind_eq_some_iff.mp ok
    exact ⟨deps,transfer has fires rule path t out (api t deps first) last⟩
  · unfold derive at ok
    rw [Bool.eq_false_iff.mpr valid] at ok
    contradiction

-- Acyclic replay starts with one unit of fuel per plan. Missing or
-- cyclic references cannot establish an input. Nothing here proves
-- that the extractor listed every necessary edge.
def ready (rows : List Plan) (live : String → Bool) : Nat → Plan → Bool
  | 0, _ => false
  | n+1, p => live p.id && (derive live p).isSome && p.needs.all fun key =>
      rows.any fun q => q.id == key && ready rows live n q

inductive Uses (rows : List Plan) : Plan → Plan → Prop where
  | here : Uses rows p p
  | edge : key ∈ p.needs → q ∈ rows → q.id = key →
      Uses rows q r → Uses rows p r

theorem closure (rows : List Plan) (live : String → Bool)
    (unique : ∀ a ∈ rows, ∀ b ∈ rows, a.id = b.id → a = b)
    {p r} (path : Uses rows p r) :
    ∀ n, ready rows live n p = true →
      live r.id = true ∧ (derive live r).isSome = true := by
  induction path with
  | here =>
    intro n h
    cases n with
    | zero => contradiction
    | succ n =>
      rw [ready, Bool.and_eq_true, Bool.and_eq_true] at h
      exact h.1
  | @edge key q p r need mem eq _ ih =>
    intro n h
    cases n with
    | zero => contradiction
    | succ n =>
      rw [ready, Bool.and_eq_true] at h
      have found := List.all_eq_true.mp h.2 key need
      obtain ⟨a,ha,ok⟩ := List.any_eq_true.mp found
      have both := Bool.and_eq_true_iff.mp ok
      have same := unique a ha q mem ((eq_of_beq both.1).trans eq.symm)
      exact ih n (same ▸ both.2)

#print axioms closure
#print axioms coverage
#print axioms sound
end Derive

open Lean Derive
def main (args : List String) : IO Unit := do
  let path :: lost := args | throw (IO.userError "expected a plan file")
  let data ← IO.ofExcept (Json.parse (← IO.FS.readFile path))
  let rows ← IO.ofExcept (fromJson? (α := List Plan) data)
  unless (rows.map Plan.id).eraseDups.length == rows.length do
    throw (IO.userError "duplicate id")
  let live := fun d => !lost.contains d
  let results := rows.map fun p =>
    (p.id, if ready rows live rows.length p then derive live p else none)
  IO.println (toJson results).compress
