import Trace

namespace Mutable.Trace
open Observer

-- No restriction on the receiver edits in the callback, even when
-- it receives no array argument. Assume a normal truthy return and
-- stable held identity/class/dispatch. Nothing follows this find hit.
theorem hitInvariant {a : List Tag} {i : Nat} (h : a[i]? = some Tag.token)
    (es : List Edit) :
    replay .find i a [(es,true)] = some ([.token],[.token]) := by
  simp [replay,h]

-- Unknown truth is different from unknown mutation.
example : replay .find 0 [.token] [([],false)] = some ([.token],[.nilValue]) :=
  by decide +kernel

-- Any representable origin can be substituted by a reentrant callback.
theorem capture (o : Origin) :
    replay .select 0 [.token] [([.replace [o]],true)] =
      some ([.token],[tag o]) := by
  cases o with
  | fresh b => cases b <;> decide +kernel
  | _ => decide +kernel

theorem cannotRetain :
    ¬ ∀ es : List Edit, accept .select [.token] [(es,true)] true = true := by
  intro h
  have bad := h [.replace [.outside]]
  have no : accept .select [.token] [([.replace [.outside]],true)] true = false :=
    by decide +kernel
  rw [no] at bad
  contradiction

-- Always check the site against the whole execution relation, including
-- alternative callback effects. Required is independent of the submitter.
def Covered (runs : Path → Prop) (required : List Path) :=
  ∀ p, runs p → p ∈ required

theorem coveredRename {m result required submitted p ys zs v n id src dest}
    {sites : Fin n → Flow.Site} {runs : Path → Prop}
    (coverage : Covered runs required)
    (ok : gate m result required submitted = true) (actual : runs p)
    (run : Run m 0 (final p.1) p.2 ys zs)
    (seen : v ∈ channel result (ys,zs))
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  obtain ⟨eq,all⟩ := Bool.and_eq_true_iff.mp ok
  obtain ⟨_,rfl⟩ := of_decide_eq_true eq
  have good := List.all_eq_true.mp all p (coverage p actual)
  exact rename run (Bool.and_eq_true_iff.mp good).2 seen edits loc bound

-- Quantify out the final callback instead of enumerating edit lists.
theorem arbitraryHitRename {a : List Tag} {es : List Edit} {ys zs v n id src dest}
    {sites : Fin n → Flow.Site}
    (head : a[0]? = some Tag.token)
    (run : Run .find 0 a [(es,true)] ys zs) (seen : v ∈ zs)
    (edits : Flow.Safe id src dest sites) (loc : Tag → Fin n)
    (bound : (sites (loc .token)).edited = true) :
    Flow.old (sites (loc v)) = some id ∧ Flow.new dest (sites (loc v)) = some id := by
  have ok : accept .find a [(es,true)] true = true := by
    rw [accept, hitInvariant head es]
    rfl
  exact rename run ok seen edits loc bound

#print axioms coveredRename
#print axioms arbitraryHitRename
#print axioms cannotRetain
end Mutable.Trace

namespace Mutable.Trace
open Observer

-- The prefix may mutate the array, advance to another index or fail
-- validation. Only the edits of the final successful predicate disappear.
theorem eraseFinal (before : List Event) (es : List Edit) (i : Nat) (a : List Tag) :
    replay .find i a (before ++ [(es,true)]) =
    replay .find i a (before ++ [([],true)]) := by
  induction before generalizing i a with
  | nil => simp [replay]
  | cons e tail ih =>
    obtain ⟨writes,hit⟩ := e
    cases h : a[i]? with
    | none => simp [replay,h]
    | some x => cases hit <;> simp [replay,h,ih]

theorem finalEditsSafe (before : List Event) (es : List Edit) (a : List Tag)
    (result : Bool) :
    accept .find a (before ++ [(es,true)]) result =
    accept .find a (before ++ [([],true)]) result := by
  unfold accept
  rw [eraseFinal before es]

#print axioms eraseFinal
end Mutable.Trace

namespace Mutable.Trace
open Observer

-- A known full replacement of the very same receiver kills all prior
-- element uncertainty. It does not cancel a dispatch or alias barrier.
theorem replaceReset (before after : List Edit) (a : List Tag) (xs : List Origin) :
    batch (before ++ .replace xs :: after) a = batch after (xs.map tag) := by
  induction before generalizing a with
  | nil => simp [batch,applyEdit,span,Sigfactory.ArrayGap.splice]
  | cons e es ih => exact ih (applyEdit a e)

theorem resetReplay (before after : List Edit) (a : List Tag) (xs : List Origin)
    (m : Mode) (events : List Event) (result : Bool) :
    accept m (batch (before ++ .replace xs :: after) a) events result =
    accept m (batch after (xs.map tag)) events result := by
  rw [replaceReset]

-- A prefix overwrite alone leaves an arbitrarily bad suffix.
example : batch [.push .outside,.splice 0 1 [.fresh true]] [.token] =
    [.token,.external] := by decide +kernel
#print axioms resetReplay
end Mutable.Trace

namespace Mutable.Trace
open Observer

-- A length upper bound suffices even if no old element type is known.
theorem eraseBounded (a : List Tag) (r : Nat) (xs : List Origin) (after : List Edit)
    (bound : a.length ≤ r) :
    batch (.splice 0 r xs :: after) a = batch after (xs.map tag) := by
  simp [batch,applyEdit,span,Sigfactory.ArrayGap.splice,List.drop_eq_nil_of_le bound]

-- For exact erasure, the bound is also necessary (before further edits).
theorem eraseIff (a : List Tag) (r : Nat) (xs : List Origin) :
    applyEdit a (.splice 0 r xs) = xs.map tag ↔ a.length ≤ r := by
  constructor
  · intro eq
    have size := congrArg List.length eq
    simp [applyEdit,span,Sigfactory.ArrayGap.splice] at size
    omega
  · exact eraseBounded a r xs []

#print axioms eraseIff
end Mutable.Trace
