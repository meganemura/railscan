import Body
open Body
namespace Layers

structure Claim where
  expr : Expr
  entry : World → State → Prop
  result : World → State → V → State → Prop

def Sound (c : Claim) :=
  ∀ w s n v t, c.entry w s → Allows w n c.expr s (.normal v) t → c.result w s v t

-- Local proof obligations are implications, not grants of lower-layer results.
structure ProofGraph where
  claim : Nat → Claim
  deps : Nat → List Nat
  current : Nat → Bool
  rule : ∀ i, current i = true → (∀ j ∈ deps i, Sound (claim j)) → Sound (claim i)

def ready (g : ProofGraph) : Nat → Nat → Bool
  | 0,_ => false
  | n+1,i => g.current i && (g.deps i).all (ready g n)

theorem closed (g : ProofGraph) (ok : ready g n i = true) : Sound (g.claim i) := by
  induction n generalizing i with
  | zero => cases ok
  | succ n ih =>
    simp only [ready,Bool.and_eq_true,List.all_eq_true] at ok
    exact g.rule _ ok.1 (fun j mem => ih (ok.2 j mem))

inductive Depends (g : ProofGraph) : Nat → Nat → Prop
  | self : Depends g i i
  | next : j ∈ g.deps i → Depends g j k → Depends g i k

theorem withdraw (path : Depends g i k) (stale : g.current k = false) :
    ready g n i = false := by
  induction path generalizing n with
  | self => cases n <;> simp [ready,stale]
  | next h _ ih =>
    cases n with
    | zero => rfl
    | succ n =>
      apply Bool.eq_false_iff.mpr
      intro ok
      simp only [ready,Bool.and_eq_true,List.all_eq_true] at ok
      have good := ok.2 _ h
      rw [ih stale] at good
      cases good

-- A missing fall-through contract (bottom) must rule out every ok exit.
-- Explicit method returns are distinct from ordinary expression results.
abbrev Predicate := V → State → Prop
def Covers (arms : List Predicate) (v : V) (t : State) := ∃ p ∈ arms, p v t

theorem unionRule {c : Claim} {ends returns : List Predicate}
    (fall : ∀ w s n v t, c.entry w s → (eval w n c.expr).run s = (.ok v,t) → Covers ends v t)
    (early : ∀ w s n v t, c.entry w s → (eval w n c.expr).run s = (.error (.ret v),t) →
      Covers returns v t)
    (emit : ∀ w s v t, c.entry w s → Covers (ends ++ returns) v t → c.result w s v t) :
    Sound c := by
  intro w s n v t input ok
  apply emit _ _ _ _ input
  have h := ok.1
  unfold Body.run at h
  cases ev : (eval w n c.expr).run s with
  | mk res u =>
    rw [ev] at h
    cases res with
    | ok x =>
      cases h
      obtain ⟨p,mem,yes⟩ := fall _ _ _ _ _ input ev
      exact ⟨p,List.mem_append_left _ mem,yes⟩
    | error e =>
      cases e <;> cases h
      obtain ⟨p,mem,yes⟩ := early _ _ _ _ _ input ev
      exact ⟨p,List.mem_append_right _ mem,yes⟩

#print axioms closed
#print axioms withdraw
#print axioms unionRule
end Layers

namespace Layers
structure Certificate where
  inputs : List String
  output : List String
  deriving Lean.FromJson

def compatible (c : Certificate) : Bool :=
  !c.inputs.isEmpty && c.inputs.all c.output.contains

def meaning (denote : String → Predicate) (types : List String) :=
  types.map denote

theorem emission (ok : compatible c = true) (denote : String → Predicate)
    (accepted : Covers (meaning denote c.inputs) v t) :
    Covers (meaning denote c.output) v t := by
  obtain ⟨p,h,pv⟩ := accepted
  obtain ⟨a,mem,rfl⟩ := List.mem_map.mp h
  simp only [compatible,Bool.and_eq_true,List.all_eq_true,List.contains_iff_mem] at ok
  exact ⟨denote a,List.mem_map.mpr ⟨a,ok.2 a mem,rfl⟩,pv⟩

theorem verified {claim : Claim} (denote : String → Predicate)
    (ok : compatible ⟨ends ++ returns,output⟩ = true)
    (fall : ∀ w s n v t, claim.entry w s → (eval w n claim.expr).run s = (.ok v,t) →
      Covers (meaning denote ends) v t)
    (early : ∀ w s n v t, claim.entry w s → (eval w n claim.expr).run s = (.error (.ret v),t) →
      Covers (meaning denote returns) v t)
    (decoded : ∀ w s v t, claim.entry w s → Covers (meaning denote output) v t →
      claim.result w s v t) : Sound claim := by
  apply unionRule fall early
  intro w s v t input covered
  apply decoded _ _ _ _ input
  apply emission ok denote
  simpa [meaning] using covered
#print axioms verified
end Layers

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Layers.Certificate))
  IO.println (Lean.toJson (rs.map Layers.compatible)).compress
