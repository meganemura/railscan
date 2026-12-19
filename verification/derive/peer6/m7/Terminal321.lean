namespace Terminal321

inductive Value where
  | integer (i : Int)
  | array (items : List Value)
  | other

inductive Ty where
  | integer | integers
  deriving DecidableEq

inductive Expr where
  | lit (n : Int)
  | vector (xs : List Int)
  | localRead (name : String)
  deriving DecidableEq

abbrev Env := String → Value

def eval (env : Env) : Expr → Value
  | .lit n => .integer n
  | .vector xs => .array (xs.map Value.integer)
  | .localRead n => env n

def accepts (write read : String) (e : Expr) : Option Ty :=
  if write != read then none else
  match e with
  | .lit _ => some .integer
  | .vector (_ :: _) => some .integers
  | _ => none

def has : Ty → Value → Prop
  | .integer, .integer _ => True
  | .integers, .array vs => ∀ v ∈ vs, ∃ n, v = .integer n
  | _, _ => False

-- Arbitrary normal prefixes, with a separate relation for bypass exits.
def tail (env : Env) (w r : String) (e : Expr) :=
  (fun k => if k = w then eval env e else env k) r

inductive Normal (reach : Env → Prop) (early : Value → Prop)
    (w r : String) (e : Expr) : Value → Prop
  | final : reach env → Normal reach early w r e (tail env w r e)
  | bypass : early v → Normal reach early w r e v

theorem overwrite (h : accepts w r e = some t) (env : Env) :
    has t (tail env w r e) := by
  by_cases eq : w = r
  · subst r
    simp only [tail, ite_true]
    cases e with
    | lit n => simp [accepts] at h; subst t; trivial
    | localRead => simp [accepts] at h
    | vector xs =>
      cases xs with
      | nil => simp [accepts] at h
      | cons x xs =>
        simp [accepts] at h
        subst t
        intro v mem
        obtain ⟨n,_,rfl⟩ := List.mem_map.mp mem
        exact ⟨n,rfl⟩
  · simp [accepts,eq] at h

theorem exact (h : accepts w r e = some t) :
    (∀ v, Normal reach early w r e v → has t v) ↔
    (∀ v, early v → has t v) := by
  constructor
  · exact fun all v ev => all v (.bypass ev)
  · intro valid v run
    cases run with
    | final => exact overwrite h _
    | bypass ev => exact valid _ ev

#print axioms exact
end Terminal321

namespace Terminal321

-- The admitted prefix contains only ordinary local computation, sequencing
-- and conditionals. Exceptional and divergent paths have no normal result.
inductive Prefix where
  | atom
  | seq (a b : Prefix)
  | branch (test yes no : Prefix)
  | escape (v : Value)

def allowed : Prefix → Bool
  | .atom => true
  | .seq a b => allowed a && allowed b
  | .branch c a b => allowed c && allowed a && allowed b
  | .escape _ => false

inductive Escapes : Prefix → Value → Prop
  | direct : Escapes (.escape v) v
  | left : Escapes a v → Escapes (.seq a b) v
  | right : Escapes b v → Escapes (.seq a b) v
  | guard : Escapes c v → Escapes (.branch c a b) v
  | yes : Escapes a v → Escapes (.branch c a b) v
  | no : Escapes b v → Escapes (.branch c a b) v

theorem noBypass (run : Escapes p v) : allowed p = false := by
  induction run <;> simp_all [allowed]

theorem recover (safe : allowed p = true) (h : accepts w r e = some t)
    (run : Normal reach (Escapes p) w r e v) : has t v := by
  apply (exact h).mpr _ _ run
  intro _ esc
  have bad := noBypass esc
  simp [safe] at bad

example : Normal (fun _ => True) (Escapes (.escape .other)) "x" "x" (.lit 1) .other ∧
    ¬ has .integer .other := ⟨.bypass .direct, id⟩

#print axioms recover
end Terminal321

open Terminal321 in
def main (args : List String) : IO Unit := do
  for arg in args do
    match arg.splitOn ":" with
    | [w,r,k] =>
      let e := if k == "int" then Expr.lit 0 else if k == "ints" then
        Expr.vector [0] else Expr.localRead w
      IO.println (match accepts w r e with
        | some .integer => "::Integer"
        | some .integers => "::Array[::Integer]"
        | none => "hold")
    | _ => throw (IO.userError "shape")
