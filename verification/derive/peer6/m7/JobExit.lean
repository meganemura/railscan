import Lean.Data.Json
import RestFrame
namespace JobExit
inductive Shape where
  | null | success | rows
  deriving DecidableEq, Lean.FromJson, Lean.ToJson, Repr

inductive Plan where
  | bare | fail | system | execute
  | branch (left right : Plan)
  | prefixEffect (tail : Plan)
  | forward (key : String) (inner : Plan)
  deriving DecidableEq, Lean.FromJson, Lean.ToJson, Repr

def infer : Plan → List Shape
  | .bare => [.null]
  | .fail => []
  | .system => [.success]
  | .execute => [.rows]
  | .branch l r => (infer l ++ infer r).eraseDups
  | .prefixEffect t | .forward _ t => infer t

-- Arbitrary effects before a tail. Branch choice is unrestricted.
-- Forwarding preserves the returned object, but not necessarily state.
structure World (S V : Type) where
  nilValue : V
  trueValue : V
  rows : V → Prop
  system : S → V → S → Prop
  execute : S → V → S → Prop

variable {S V : Type} {w : World S V}
inductive Normal (w : World S V) : Plan → S → V → S → Prop where
  | bare : Normal w .bare s w.nilValue s
  | system : w.system s v t → Normal w .system s v t
  | execute : w.execute s v t → Normal w .execute s v t
  | left : Normal w l s v t → Normal w (.branch l r) s v t
  | right : Normal w r s v t → Normal w (.branch l r) s v t
  | effect : Normal w p mid v t → Normal w (.prefixEffect p) s v t
  | forward : Normal w p mid v post → Normal w (.forward key p) s v t

def denotes (w : World S V) (v : V) : Shape → Prop
  | .null => v = w.nilValue
  | .success => v = w.trueValue
  | .rows => w.rows v

structure Public (w : World S V) : Prop where
  sys : ∀ s v t, w.system s v t → v = w.trueValue
  sql : ∀ s v t, w.execute s v t → w.rows v

theorem sound (api : Public w) (run : Normal w p s v t) :
    ∃ k ∈ infer p, denotes w v k := by
  induction run with
  | bare => exact ⟨.null, by simp [infer],rfl⟩
  | system e => exact ⟨.success,by simp [infer],api.sys _ _ _ e⟩
  | execute e => exact ⟨.rows,by simp [infer],api.sql _ _ _ e⟩
  | effect _ ih | forward _ ih => exact ih
  | left _ ih =>
    obtain ⟨k,m,d⟩ := ih
    exact ⟨k,by simp [infer,m],d⟩
  | right _ ih =>
    obtain ⟨k,m,d⟩ := ih
    exact ⟨k,by simp [infer,m],d⟩

theorem universal {step done} {start : T} (api : Public w)
    (hidden : RestFrame.Hidden (V:=V) (S:=T) step done)
    (lower : ∀ v, RestFrame.Run step done [] start v → ∃ t, Normal w p s v t) :
    ∀ (A : V → Prop) args, (∀ x ∈ args, A x) → ∀ v,
      RestFrame.Run step done args start v → ∃ k ∈ infer p, denotes w v k := by
  refine RestFrame.polymorphic (s := start) (R := fun v => ∃ k ∈ infer p, denotes w v k) hidden ?_
  intro v run
  obtain ⟨t,e⟩ := lower v run
  exact sound api e

def deps : Plan → List String
  | .bare => []
  | .fail => ["raise"]
  | .system => ["systemExceptionTrue"]
  | .execute => ["sqlitePragma"]
  | .branch l r => deps l ++ deps r
  | .prefixEffect t => deps t
  | .forward key t => key :: deps t

def valid (live : String → Bool) (p : Plan) := (deps p).all live

theorem revoke (hit : key ∈ deps p) (cut : live key = false) :
    valid live p = false := by
  apply Bool.eq_false_iff.mpr
  intro ok
  have yes := List.all_eq_true.mp ok key hit
  simp [cut] at yes

#print axioms universal
#print axioms revoke
end JobExit
open JobExit
structure Request where
  owner : String
  plan : Plan
  deriving Lean.FromJson
def spell : Shape → String
  | .null => "nil"
  | .success => "true"
  | .rows => "::Array[::Hash[::String, ::Integer]]"

def main (args : List String) : IO Unit := do
  let rows ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile args.head!) >>= Lean.fromJson? (α := List Request))
  let mut lines := []
  for r in rows do
    let live := fun k => !((args.drop 2).contains k)
    if !valid live r.plan then continue
    let ts := (infer r.plan).map spell
    if ts.isEmpty then throw (IO.userError "no normal result")
    lines := lines ++ ["class " ++ r.owner ++ "\n  def perform: [A] (*A) -> (" ++ String.intercalate " | " ts ++ ")\nend\n"]
  IO.FS.writeFile args[1]! (String.join lines)
