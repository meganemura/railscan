import Recovery

/-!
Premises that Recovery.lean leaves open, stated as hypotheses so that a
recovery must discharge them.

H10: an interpolated definition name runs Ruby code (`to_s`, a definition
hook) before the method is installed. That code can write the method table.
The fixed-end test of Recovery.maintain only covers the install itself, so
every effect that runs during a write must also keep the target's value.

H12: `@x ||= rhs` returns the stored value on a truthy hit. A hit returns
whatever was stored last, by any writer, so the cached arm of the union must
cover every write to the slot, not only the memo's own store.
-/

namespace RecoveryEffects
open Recovery

variable {V : Type}

/-- A definition step. `effect` is the Ruby code that runs while the name
is built and the hooks run. The middle bytes may depend on the state after
that code. -/
structure Step (V : Type) where
  effect : (Name → V) → (Name → V)
  left : Name
  middle : (Name → V) → Name
  right : Name
  value : V

def run (prev : Name → V) (s : Step V) : Name → V :=
  let mid := s.effect prev
  install mid (s.left ++ s.middle mid ++ s.right) s.value

/-- The premise `interpolation_effects`: the code that runs during the
step keeps `ok` at the target. -/
def effectsKeep (target : Name) (ok : V → Prop) (s : Step V) :=
  ∀ table : Name → V, ok (table target) → ok ((s.effect table) target)

theorem maintainEffects {ok : V → Prop} {target : Name}
    (prev : Name → V) (steps : List (Step V))
    (base : ok (prev target))
    (effects : ∀ s ∈ steps, effectsKeep target ok s)
    (installs : ∀ s ∈ steps, possible s.left s.right target → ok s.value) :
    ok ((steps.foldl run prev) target) := by
  induction steps generalizing prev with
  | nil => exact base
  | cons s ss ih =>
    apply ih
    · have mid := effects s (by simp) prev base
      unfold run install
      split
      · rename_i h
        exact installs s (by simp) (exactName.mpr ⟨_, h⟩)
      · exact mid
    · exact fun x m => effects x (by simp [m])
    · exact fun x m => installs x (by simp [m])

/-- Without `interpolation_effects`, a fixed-end miss proves nothing: the
name `ab` cannot be the target `t`, yet the code that builds it rewrites `t`. -/
def hookStep : Step Nat where
  effect := fun table n => if n = [116] then 42 else table n
  left := [97]
  middle := fun _ => []
  right := [98]
  value := 7

example : ¬ possible hookStep.left hookStep.right [116] := by
  simp [possible, hookStep]

example : (run (fun _ => 0) hookStep) [116] = 42 := by decide

#print axioms maintainEffects
end RecoveryEffects

namespace RecoveryEffects
open Recovery

variable {S K V : Type}

/-- The premise `cache_hits`: every value that any writer stores in the
slot is admitted by the cached arm. `writes` lists every writer of the
slot, the memo's own store included. -/
def slotInvariant (admits : S → K → V → Prop) (cached : List K)
    (slot : S → V) (truthy : V → Prop) (s : S) :=
  truthy (slot s) → unionBound admits cached s (slot s)

theorem writesKeepSlot {admits : S → K → V → Prop} {cached : List K}
    {slot : S → V} {truthy : V → Prop}
    (writes : List (S → S)) (s : S)
    (base : slotInvariant admits cached slot truthy s)
    (each : ∀ w ∈ writes, ∀ t, slotInvariant admits cached slot truthy t →
      slotInvariant admits cached slot truthy (w t)) :
    slotInvariant admits cached slot truthy (writes.foldl (fun t w => w t) s) := by
  induction writes generalizing s with
  | nil => exact base
  | cons w ws ih =>
    exact ih (w s) (each w (by simp) s base) (fun x m => each x (by simp [m]))

/-- The slot invariant gives the `hits` hypothesis of Recovery.memoUnion
when a hit reads the slot and leaves the state as it was. -/
theorem hitsFromSlot {admits : S → K → V → Prop} {cached : List K}
    {slot : S → V} {truthy : V → Prop}
    (inv : ∀ s, slotInvariant admits cached slot truthy s) :
    ∀ s v t, (v = slot s ∧ t = s) → truthy v → unionBound admits cached t v := by
  intro s v t h q
  obtain ⟨hv, ht⟩ := h
  subst hv ht
  exact inv t q

/-- Without `cache_hits` coverage: a writer outside the memo stores a
string, so `@x ||= 1` returns a string although both arms name Integer. -/
inductive Val | int (n : Nat) | str (s : String) | nil
deriving DecidableEq

def truthyVal : Val → Prop
  | .nil => False
  | _ => True

def isInt : Unit → Unit → Val → Prop
  | _, _, .int _ => True
  | _, _, _ => False

example : truthyVal (.str "a") ∧ ¬ unionBound isInt [()] () (Val.str "a") := by
  refine ⟨trivial, ?_⟩
  rintro ⟨_, _, h⟩
  exact h

#print axioms writesKeepSlot
#print axioms hitsFromSlot
end RecoveryEffects

namespace RecoveryEffects

/-!
A body withholds its result when a call in it types as bot
(Project#partial_result?), because a bot that is not honest can let a
value out that no exit type covers: `loop` returns StopIteration#result.
A call that reaches Kernel#raise never continues. The premise `honest_bot`
says so, and then the typed exits bound the result.
-/

variable {V : Type}

/-- What one statement does when it runs. -/
inductive Outcome (V : Type)
  | next
  | exit (v : V)
  | diverge

/-- The value a sequence returns, or none when it diverges. A sequence
that runs to its end returns `last`. -/
def runSeq (last : V) : List (Outcome V) → Option V
  | [] => some last
  | .next :: rest => runSeq last rest
  | .exit v :: _ => some v
  | .diverge :: _ => none

/-- A statement the checker typed as bot. If it is honest, it diverges. -/
def honest (typedBot : Bool) (o : Outcome V) : Prop :=
  typedBot = true → o = .diverge

theorem typedExitsBound {ok : V → Prop} {last : V}
    (stmts : List (Bool × Outcome V))
    (lastOk : ok last)
    (exits : ∀ p ∈ stmts, p.1 = false → ∀ v, p.2 = .exit v → ok v)
    (honestBot : ∀ p ∈ stmts, honest p.1 p.2) :
    ∀ v, runSeq last (stmts.map Prod.snd) = some v → ok v := by
  induction stmts with
  | nil => intro v h; simp [runSeq] at h; exact h ▸ lastOk
  | cons p ps ih =>
    intro v h
    obtain ⟨b, o⟩ := p
    have hon := honestBot (b, o) (by simp)
    cases o with
    | next =>
      exact ih (fun q m => exits q (by simp [m])) (fun q m => honestBot q (by simp [m])) v
        (by simpa [runSeq] using h)
    | exit w =>
      cases b with
      | true => exact absurd (hon rfl) (by simp)
      | false =>
        simp [runSeq] at h
        exact h ▸ exits (false, .exit w) (by simp) rfl w rfl
    | diverge => simp [runSeq] at h

/-- Without `honest_bot`: a statement typed bot that returns, as loop does
on StopIteration, lets out a value that no typed exit covers. -/
example : runSeq (V := Nat) 1 [Outcome.exit 7] = some 7 ∧ ¬ honest true (Outcome.exit (7 : Nat)) := by
  refine ⟨rfl, ?_⟩
  intro h
  cases h rfl

#print axioms typedExitsBound
end RecoveryEffects
