import Translation
import LayerCore
import Terminal
open Body Translation
namespace SourceRule

abbrev Post := V → State → Prop

-- Discharge call obligations with an active public contract or a checked
-- lower-layer lemma. No totality or no-exception premise.
def call (w : World) (site : String) (r : V) (s : State) (post : Post) :=
  ∀ v h, w.send site r [] s.heap = some (.ok v,h) → post v {s with heap := h}

def wp (w : World) : Source → State → Post → Prop
  | .nilLit,s,p => p .null s
  | .truth b,s,p => p (.bool b) s
  | .selfRef,s,p => p w.self s
  | .variable k,s,p => p (Body.read s.locals k) s
  | .field k,s,p => p (Body.read s.heap k) s
  | .group e,s,p => wp w e s p
  | .choose test a b,s,p =>
    wp w test s fun v t => if truthy v then wp w a t p else wp w b t p
  | .short stop a b,s,p =>
    wp w a s fun v t => if truthy v == stop then p v t else wp w b t p
  | .assign field k rhs,s,p =>
    wp w rhs s fun v t => p v (if field then {t with heap := write t.heap k v}
      else {t with locals := write t.locals k v})
  | .message safe site receiver,s,p =>
    wp w receiver s fun v t =>
      if safe then match v with
        | .null => p .null t
        | _ => call w site v t p
      else call w site v t p

def Good (m : M V) (s : State) (p : Post) :=
  match m.run s with
  | (.ok v,t) => p v t
  | (.error (.ret _),_) => False
  | _ => True

theorem seq {m : M V} {k : V → M V}
    (h : Good m s (fun v t => Good (k v) t p)) : Good (m >>= k) s p := by
  unfold Good at *
  rw [Terminal.step]
  generalize m.run s = pair at *
  cases pair with
  | mk a u => cases a with
    | ok => exact h
    | error e => cases e <;> exact h

theorem invokeOK (h : call w site v s p) : Good (invoke w site v []) s p := by
  change Good (finish (w.send site v [] s.heap)) s p
  cases eq : w.send site v [] s.heap with
  | none => trivial
  | some z =>
    obtain ⟨r,t⟩ := z
    cases r with
    | ok x => exact h x t eq
    | error => trivial

theorem monotone (e : Source) : ∀ s p q, wp w e s p →
    (∀ v t, p v t → q v t) → wp w e s q := by
  induction e <;> intro s p q h sub <;> simp only [wp] at *
  all_goals try exact sub _ _ h
  case group ih => exact ih s p q h sub
  case short ih₁ ih₂ =>
    apply ih₁ _ _ _ h
    intro v t a
    split at a <;> simp_all
    exact ih₂ _ _ _ a sub
  case choose it ia ib =>
    apply it _ _ _ h
    intro v t a
    split at a <;> simp_all
    · exact ia _ _ _ a sub
    · exact ib _ _ _ a sub
  case assign ih => exact ih _ _ _ h fun _ _ => sub _ _
  case message safe site r ih =>
    apply ih _ _ _ h
    intro v t a
    cases safe <;> cases v <;> first | exact sub _ _ a | exact fun x y eq => sub _ _ (a x y eq)

theorem sufficient (w : World) (n : Nat) :
    ∀ e s p, wp w e s p → Good (execute w n e) s p := by
  induction n with
  | zero => intro e s p _; rw [execute]; trivial
  | succ n ih =>
    intro e s p h
    cases e <;> rw [execute] <;> rw [wp] at h
    all_goals try exact h
    case group => exact ih _ _ _ h
    case short stop a b =>
      apply seq
      apply ih
      apply monotone _ _ _ _ h
      intro v t ok
      split at ok
      · rename_i eq; simp only [eq, ↓reduceIte]; exact ok
      · rename_i eq; simp only [eq]; exact ih _ _ _ ok
    case choose test a b =>
      apply seq
      apply ih
      apply monotone _ _ _ _ h
      intro v t ok
      split at ok
      · rename_i eq; simp only [eq, ↓reduceIte]; exact ih _ _ _ ok
      · rename_i eq; simp only [eq]; exact ih _ _ _ ok
    case assign f k rhs =>
      apply seq
      apply ih
      apply monotone _ _ _ _ h
      intro v t ok
      cases f <;> exact ok
    case message safe k r =>
      apply seq
      apply ih
      apply monotone _ _ _ _ h
      intro v t ok
      cases safe <;> cases v <;> first | exact ok | exact invokeOK ok

theorem checked {c : Layers.Claim} (matched : accepts src c.expr = true)
    (rule : ∀ w s, c.entry w s → wp w src s (c.result w s)) : Layers.Sound c := by
  intro w s n v t h ok
  cases n with
  | zero => cases ok.1
  | succ n =>
    have observed := ((bridge w n _ _ matched s t (.normal v)).mp ok).1
    have good := sufficient w n src s _ (rule w s h)
    unfold observe at observed
    unfold Good at good
    generalize (execute w n src).run s = pair at *
    cases pair with
    | mk res post =>
      cases res with
      | ok => cases observed; exact good
      | error e => cases e <;> cases observed; exact False.elim good
#print axioms checked
end SourceRule

namespace SourceRule
-- Receiver contracts checked at the heap actually reached by each send.
def Sends (w : World) (k : String) (pre post : V → Prop) :=
  ∀ x h v u, pre x → w.send k x [] h = some (.ok v,u) → post v

def triple (a b c : String) :=
  Source.message false c (.message false b (.message false a .selfRef))

theorem chain3 {c : Layers.Claim} {A B C : V → Prop}
    (matchIR : accepts (triple k l m) c.expr = true)
    (rules : ∀ w s, c.entry w s →
      Sends w k (· = w.self) A ∧ Sends w l A B ∧ Sends w m B C)
    (out : ∀ w s v t, C v → c.result w s v t) : Layers.Sound c := by
  apply checked matchIR
  intro w s pre
  obtain ⟨one,two,three⟩ := rules w s pre
  simp only [triple,wp,Bool.false_eq_true,↓reduceIte,call]
  intro x h hx y u hy z t hz
  exact out _ _ _ _ (three _ _ _ _ (two _ _ _ _ (one _ _ _ _ rfl hx) hy) hz)

theorem family {base : Layers.Claim} (matched : accepts .nilLit base.expr = true)
    (nilOK : ∀ w s, base.entry w s → base.result w s .null s)
    (overrides : ∀ c ∈ alternatives, Layers.Sound c) :
    ∀ c ∈ base :: alternatives, Layers.Sound c := by
  intro c mem
  rcases List.mem_cons.mp mem with rfl|other
  · apply checked matched
    exact fun w s h => nilOK w s h
  · exact overrides c other
#print axioms chain3
#print axioms family
end SourceRule

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rs ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List Translation.Input))
  IO.println (Lean.toJson (rs.map fun r => Translation.accepts r.src r.ir)).compress
