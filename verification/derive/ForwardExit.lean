import Lean.Data.Json
set_option synthInstance.maxSize 4096
namespace ForwardExit
abbrev Row := Nat × List String
structure Plan where
  slot : Nat
  direct : List String
  targets : List Nat
deriving Lean.FromJson

def lookup (env : List Row) (i : Nat) :=
  env.flatMap fun p => if p.1 = i then p.2 else []

def infer (env : List Row) (p : Plan) :=
  (p.direct ++ p.targets.flatMap (lookup env)).eraseDups

-- A successful exit either originates locally or is forwarded unchanged.
inductive Exit (env : List Row) (p : Plan) : String → Prop where
  | localValue : t ∈ p.direct → Exit env p t
  | dispatch : i ∈ p.targets → (i,ts) ∈ env → t ∈ ts → Exit env p t

theorem sound (h : Exit env p t) : t ∈ infer env p := by
  simp only [infer,List.mem_eraseDups,List.mem_append]
  cases h with
  | localValue m => exact .inl m
  | dispatch i r m =>
    exact .inr (List.mem_flatMap.mpr ⟨_,i,List.mem_flatMap.mpr ⟨_,r,by simp [m]⟩⟩)

-- Every finite normal derivation through the entire program is covered
-- when each plan is checked against the final environment.
inductive Normal (base : List Row) (ps : List Plan) : Nat → String → Prop where
  | given : (i,ts) ∈ base → t ∈ ts → Normal base ps i t
  | direct : p ∈ ps → t ∈ p.direct → Normal base ps p.slot t
  | call : p ∈ ps → i ∈ p.targets → Normal base ps i t → Normal base ps p.slot t

abbrev complete (base : List Row) (ps : List Plan) (env : List Row) :=
  (∀ r ∈ base, r ∈ env) ∧ (∀ p ∈ ps,
    (p.slot,infer env p) ∈ env ∧ ∀ i ∈ p.targets, lookup env i ≠ [])

theorem program (ok : complete base ps env) (h : Normal base ps i t) :
    ∃ ts, (i,ts) ∈ env ∧ t ∈ ts := by
  induction h with
  | given r mem => exact ⟨_,ok.1 _ r,mem⟩
  | direct p mem => exact ⟨_,(ok.2 _ p).1,sound (.localValue mem)⟩
  | call p target _ ih =>
    obtain ⟨ts,r,m⟩ := ih
    exact ⟨_,(ok.2 _ p).1,sound (.dispatch target r m)⟩

inductive Round (α : Type) where
  | finish
  | skip (rest : Round α)
  | stop (value : α)
def reverseEach (xs : List α) : Round (Option (List α)) → Option (List α)
  | .finish => some xs
  | .skip r => reverseEach xs r
  | .stop v => v
inductive Bare : Round (Option (List α)) → Prop where
  | done : Bare .finish
  | next : Bare r → Bare (.skip r)
  | brk : Bare (.stop none)

theorem bareBreak (xs : List α) (h : Bare r) :
    reverseEach xs r = some xs ∨ reverseEach xs r = none := by
  induction h <;> simp_all [reverseEach]
end ForwardExit
#print axioms ForwardExit.program
#print axioms ForwardExit.sound
#print axioms ForwardExit.bareBreak
open Lean ForwardExit
def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let .ok (base,plans) := Json.parse raw >>= fromJson? (α := List Row × List Plan)
    | throw (IO.userError "bad input")
  let mut env := base
  for p in plans do
    if env.any (fun r => r.1 == p.slot) || p.targets.any (fun i => (lookup env i).isEmpty) then
      throw (IO.userError "missing or duplicate target")
    let ts := infer env p
    if ts.isEmpty then throw (IO.userError "no evidence")
    env := (p.slot,ts) :: env
  letI : Decidable (complete base plans env) := by unfold complete; infer_instance
  if complete base plans env then IO.println (toJson env).compress
  else throw (IO.userError "incomplete final environment")
