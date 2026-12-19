import Lean
import LastWriteMap
namespace HelperReadback
open LastWriteMap
abbrev Cell := Nat × String

inductive Effect where
  | preserve
  | writeArg
  | unknown
  deriving Lean.FromJson, DecidableEq

def next (_known : Bool) : Effect → Bool
  | .preserve => _known
  | .writeArg => true
  | .unknown => false

variable {V : Type}
-- Effects are relative to the same object identity and field. Each segment
-- may contain further calls. A summary describes only its normal return.
inductive Segment (k : Cell) (arg : V) (s : Log Cell V) : Effect → Log Cell V → Prop
  | frame : lookup t k = lookup s k → Segment k arg s .preserve t
  | store : Segment k arg s .writeArg (s ++ [(k,some arg)])
  | arbitrary : Segment k arg s .unknown t

inductive Exec (k : Cell) (arg : V) : Log Cell V → List Effect → Log Cell V → Prop
  | done : Exec k arg s [] s
  | step : Segment k arg s e t → Exec k arg t es u → Exec k arg s (e::es) u

theorem unrelated (diff : other ≠ k) : Segment k arg s .preserve (s ++ [(other,v)]) :=
  .frame (by simp [append,diff])

theorem invariant (run : Exec k arg s es t) (init : known = true → lookup s k = some arg)
    (ok : es.foldl next known = true) : lookup t k = some arg := by
  induction run generalizing known with
  | done => exact init ok
  | step first _ ih =>
    apply ih _ ok
    cases first with
    | frame eq => exact fun h => eq.trans (init h)
    | store => simp [append]
    | arbitrary => simp [next]

-- The helper result is unconstrained and never used to type the reader.
inductive Call (k : Cell) (arg : V) (es : List Effect) : V → V → Prop
  | normal (ignored : V) : Exec k arg s es t → lookup t k = some out →
      Call k arg es ignored out

theorem generic (r : Call k arg es ignored out) (ok : es.foldl next false = true)
    (P : V → Prop) (input : P arg) : P out := by
  cases r with
  | normal _ steps read =>
    have eq := invariant steps (known := false) (by simp) ok
    exact (Option.some.inj (eq.symm.trans read)) ▸ input

-- Every failed effect sequence has a countermodel in the abstract semantics.
theorem witness (k : Cell) (es : List Effect) (s : Log Cell Bool)
    (init : lookup s k = some known) :
    ∃ t, Exec k true s es t ∧ lookup t k = some (es.foldl next known) := by
  induction es generalizing s known with
  | nil => exact ⟨s,.done,init⟩
  | cons e es ih =>
    cases e with
    | preserve =>
      obtain ⟨t,r,h⟩ := ih s init
      exact ⟨t,.step (.frame rfl) r,h⟩
    | writeArg =>
      obtain ⟨t,r,h⟩ := ih (known := true) (s ++ [(k,some true)]) (by simp [append])
      exact ⟨t,.step .store r,h⟩
    | unknown =>
      obtain ⟨t,r,h⟩ := ih (known := false) (s ++ [(k,some false)]) (by simp [append])
      exact ⟨t,.step .arbitrary r,h⟩

theorem sharp (k : Cell) (es : List Effect) :
    es.foldl next false = true ↔ ∀ out, Call k true es false out → out = true := by
  constructor
  · exact fun ok _ r => generic r ok (fun x => x = true) rfl
  · intro all
    obtain ⟨t,r,h⟩ := witness k es [(k,some false)] (known := false) (by simp [lookup])
    exact all _ (.normal false r h)
#print axioms sharp
end HelperReadback

namespace HelperReadback
structure Certificate where
  paths : List (List Effect)
  sameCell : Bool
  plainReader : Bool
  exhaustive : Bool
  typeStable : Bool
  deriving Lean.FromJson

def identityCheck (c : Certificate) :=
  c.sameCell && c.plainReader && c.exhaustive && !c.paths.isEmpty &&
  c.paths.all (fun es => es.foldl next false)

def check (c : Certificate) := c.typeStable && identityCheck c

theorem accepted {V : Type} {arg ignored out : V} (ok : identityCheck c = true) (covered : es ∈ c.paths)
    (run : Call k arg es ignored out) (P : V → Prop) (input : P arg) : P out :=
  generic run (List.all_eq_true.mp ((Bool.and_eq_true _ _).mp ok).2 es covered) P input
-- For heap-dependent types, equality of addresses alone is insufficient.
theorem temporal {V S : Type} {arg ignored out : V} {s t : S}
    (ok : check c = true) (covered : es ∈ c.paths)
    (run : Call k arg es ignored out) (P : S → V → Prop)
    (meaning : c.typeStable = true → P s arg → P t arg)
    (input : P s arg) : P t out := by
  obtain ⟨stable,identity⟩ := (Bool.and_eq_true _ _).mp ok
  exact accepted identity covered run (P t) (meaning stable input)

theorem precisely {V S : Type} {arg ignored out : V} {s t : S}
    (ok : identityCheck c = true) (covered : es ∈ c.paths)
    (run : Call k arg es ignored out) (P : S → V → Prop) (input : P s arg) :
    P t out ↔ (P s arg → P t arg) := by
  have eq : out = arg := accepted ok covered run (fun v => v = arg) rfl
  subst out
  exact ⟨fun post _ => post,fun stable => stable input⟩

#print axioms temporal
#print axioms precisely
#print axioms accepted

-- Content covariance for a read snapshot. Future mutation requires
-- additional obligations. This is not a mutable-array subtyping rule.
def content (E : W → Prop) (s : Nat → List W) (arg : Nat) :=
  ∀ x ∈ s arg, E x

theorem allElements {W : Type} {s t : Nat → List W}
    (ok : identityCheck c = true) (covered : es ∈ c.paths)
    (run : Call k (arg : Nat) es ignored out) :
    (∀ E : W → Prop, content E s arg → content E t out) ↔
      ∀ x ∈ t arg, x ∈ s arg := by
  have eq : out = arg := accepted ok covered run (fun v => v = arg) rfl
  subst out
  constructor
  · exact fun h => h (fun x => x ∈ s arg) (fun _ h => h)
  · exact fun sub _ pre x post => pre x (sub x post)

inductive Edit where
  | restrict
  | restore
  | arbitrary
  deriving Lean.FromJson

def clean (prior : Bool) : Edit → Bool
  | .restrict => prior
  | .restore => true
  | .arbitrary => false

inductive Changes (original : List W) : List W → List Edit → List W → Prop
  | endState : Changes original xs [] xs
  | restrict : (∀ x ∈ ys, x ∈ xs) → Changes original ys es zs →
      Changes original xs (.restrict::es) zs
  | restore : Changes original original es zs → Changes original xs (.restore::es) zs
  | arbitrary : Changes original ys es zs → Changes original xs (.arbitrary::es) zs

theorem subsetOK {W : Type} {xs ys original : List W}
    (r : Changes original xs edits ys)
    (before : known = true → ∀ x ∈ xs, x ∈ original)
    (pass : edits.foldl clean known = true) : ∀ x ∈ ys, x ∈ original := by
  induction r generalizing known with
  | endState => exact before pass
  | restrict sub _ ih => exact ih (fun h x m => before h x (sub x m)) pass
  | restore _ ih => exact ih (known := true) (fun _ _ m => m) pass
  | arbitrary _ ih => exact ih (known := false) (by simp) pass

theorem arrayRead {W : Type} {s t : Nat → List W}
    (ok : identityCheck c = true) (covered : es ∈ c.paths)
    (run : Call k (arg : Nat) es ignored out)
    (edits : Changes (s arg) (s arg) ops (t arg))
    (pass : ops.foldl clean true = true) :
    ∀ E : W → Prop, content E s arg → content E t out :=
  (allElements ok covered run).mpr (subsetOK edits (fun _ _ h => h) pass)

#print axioms arrayRead
#print axioms allElements
end HelperReadback

open HelperReadback
def main (args : List String) : IO Unit := do
  let dir := args.head! ++ "/"
  let cs ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "readback.json")) >>= Lean.fromJson? (α := List Certificate))
  for (c,i) in cs.zipIdx do
    let raw := if check c then
      "class ::ReadbackProbe\n  def explain: [T] (T) -> T\n  def explain_text: () -> ::String\nend\n"
      else if identityCheck c then
        "class ::ReadbackProbe\n  def explain_text: () -> ::String\nend\n"
      else ""
    IO.FS.writeFile (dir ++ s!"readback{i}.rbs") raw
  let tests ← IO.ofExcept (Lean.Json.parse (← IO.FS.readFile (dir ++ "array_ops.json")) >>= Lean.fromJson? (α := List (List Edit)))
  let decisions := tests.map fun ops => ops.foldl clean true
  unless decisions == [true,true,true,false,false,true,false] do throw (IO.userError "content")
  IO.println "seven array summaries"
