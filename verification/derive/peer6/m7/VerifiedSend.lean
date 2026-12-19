import SourceCore
open Body Translation SourceRule
namespace VerifiedSend

inductive Ty where
  | receiver | nothing | text | integer | texts | maybeText | maybeInteger | boolean
  deriving DecidableEq, Lean.FromJson

def holds (w : World) : Ty → V → Prop
  | .receiver, x => x = w.self
  | .nothing, x => x = .null
  | .text, x => ∃ s, x = .str s
  | .integer, x => ∃ i, x = .num i
  | .texts, x => ∃ ss : List String, x = .array (ss.map V.str)
  | .maybeText, x => x = .null ∨ ∃ s, x = .str s
  | .maybeInteger, x => x = .null ∨ ∃ i, x = .num i
  | .boolean, x => ∃ b, x = .bool b

def sub (a b : Ty) : Bool :=
  decide (a = b) || match a,b with
    | .nothing,.maybeText | .nothing,.maybeInteger | .integer,.maybeInteger
    | .text,.maybeText => true
    | _,_ => false

theorem widen (ok : sub a b = true) (h : holds w a x) : holds w b x := by
  cases a <;> cases b <;> first | contradiction | exact h | exact Or.inl h | exact Or.inr h

structure Edge where
  site : String
  input : Ty
  output : Ty
  deriving Lean.FromJson

def justified (w : World) (edges : List Edge) :=
  ∀ e ∈ edges, ∀ r h v t, holds w e.input r →
    w.send e.site r [] h = some (.ok v,t) → holds w e.output v

def select (edges : List Edge) (k : String) (a : Ty) :=
  edges.filter fun e => e.site == k && sub a e.input

def derive (edges : List Edge) : Source → Option Ty
  | .selfRef => some .receiver
  | .nilLit => some .nothing
  | .truth _ => some .boolean
  | .group x => derive edges x
  | .message safe k r => if safe then none else
    match derive edges r with
    | none => none
    | some a => match select edges k a with
      | [e] => some e.output
      | _ => none
  | _ => none

theorem inferOK (valid : justified w edges) (e : Source) :
    ∀ a, derive edges e = some a → ∀ s, wp w e s (fun v _ => holds w a v) := by
  induction e <;> intro a ok s <;> rw [derive] at ok
  all_goals try contradiction
  case selfRef => cases ok; exact rfl
  case nilLit => cases ok; exact rfl
  case truth b => cases ok; exact ⟨b,rfl⟩
  case group ih => exact ih _ ok s
  case message safe k r ih =>
    cases safe
    · simp only [Bool.false_eq_true,↓reduceIte] at ok
      split at ok
      · contradiction
      next b hb =>
        split at ok
        next edge eq =>
          cases ok
          have mem : edge ∈ select edges k b := by rw [eq]; simp
          obtain ⟨found,test⟩ := List.mem_filter.mp mem
          simp only [Bool.and_eq_true,beq_iff_eq] at test
          rw [wp]
          apply monotone _ _ _ _ (ih _ hb s)
          intro x u hx y heap sent
          rw [← test.1] at sent
          exact valid edge found _ _ _ _ (widen test.2 hx) sent
        next => contradiction
    · simp at ok

structure Evidence where
  src : Source
  ir : Expr
  edges : List Edge
  target : Ty
  deriving Lean.FromJson

def check (r : Evidence) :=
  accepts r.src r.ir && (derive r.edges r.src).any (fun a => sub a r.target)

def claim (r : Evidence) : Layers.Claim :=
  ⟨r.ir,fun w _ => justified w r.edges,fun w _ v _ => holds w r.target v⟩

theorem verified (ok : check r = true) : Layers.Sound (claim r) := by
  simp only [check,Bool.and_eq_true] at ok
  apply SourceRule.checked (src:=r.src) ok.1
  intro w s valid
  cases eq : derive r.edges r.src with
  | none => simp [eq] at ok
  | some a =>
    obtain ⟨_,yes⟩ := ok
    rw [eq] at yes
    apply monotone _ _ _ _ (inferOK (w:=w) (edges:=r.edges) valid r.src a eq s)
    exact fun _ _ hv => widen yes hv

#print axioms verified
end VerifiedSend

def main (args : List String) : IO Unit := do
  let raw ← IO.FS.readFile args.head!
  let rows ← IO.ofExcept (Lean.Json.parse raw >>= Lean.fromJson? (α := List VerifiedSend.Evidence))
  IO.println (Lean.toJson (rows.map VerifiedSend.check)).compress
