/-!
Discharging `honest_bot` for Kernel's never-returning methods.

The checker resolves `exit` to the core declaration ::Kernel#exit. At run
time the method that answers is the first definition of the name along the
receiver's lookup chain. The program's definitions come in front of the
core ones on every owner (a reopened Kernel replaces the core def, a
prepended module or an extended object puts its owner earlier in the
chain). The L0 premise is about core alone: with only core definitions the
name answers with a body that diverges. Then, where no program definition
has the name, whatever the chain, the answer is still that body.
-/

namespace Raising

variable {N B : Type} [BEq N] [LawfulBEq N]

/-- A definition: its owner (an id along the lookup chain), its name, and its body. -/
structure Def (N B : Type) where
  owner : Nat
  name : N
  body : B

/-- The body that answers `n` along `chain`, the first owner that defines it. -/
def answer (chain : List Nat) (defs : List (Def N B)) (n : N) : Option B :=
  chain.findSome? fun c => (defs.find? fun d => d.owner == c && d.name == n).map Def.body

omit [BEq N] [LawfulBEq N] in
theorem find_append_none {p : Def N B → Bool} {app core : List (Def N B)}
    (h : ∀ d ∈ app, p d = false) : (app ++ core).find? p = core.find? p := by
  induction app with
  | nil => rfl
  | cons d ds ih =>
    simp only [List.cons_append, List.find?_cons, h d (by simp)]
    exact ih (fun e m => h e (by simp [m]))

/-- No program definition has the name: the program answers as core does. -/
theorem answer_unshadowed (chain : List Nat) (app core : List (Def N B)) (n : N)
    (fresh : ∀ d ∈ app, d.name ≠ n) :
    answer chain (app ++ core) n = answer chain core n := by
  unfold answer
  induction chain with
  | nil => rfl
  | cons c cs ih =>
    have e : (app ++ core).find? (fun d => d.owner == c && d.name == n) = core.find? (fun d => d.owner == c && d.name == n) :=
      find_append_none fun d m => by
        have hn : (d.name == n) = false := beq_false_of_ne (fresh d m)
        rw [hn, Bool.and_false]
    simp only [List.findSome?_cons, e, ih]

/-- With the L0 premise that core answers `n` with a diverging body, every
call of `n` diverges unless the program defines `n` itself. -/
theorem honest_of_unshadowed {diverges : B → Prop} (chain : List Nat) (app core : List (Def N B))
    (n : N) (fresh : ∀ d ∈ app, d.name ≠ n)
    (l0 : ∀ b, answer chain core n = some b → diverges b) :
    ∀ b, answer chain (app ++ core) n = some b → diverges b := by
  rw [answer_unshadowed chain app core n fresh]
  exact l0

/-- A program definition of the name, here on Kernel itself (owner 0),
answers in place of core's: the premise `fresh` cannot be dropped. -/
example :
    answer [0] [(⟨0, 1, "diverge"⟩ : Def Nat String)] 1 = some "diverge" ∧
    answer [0] ([(⟨0, 1, "s"⟩ : Def Nat String)] ++ [⟨0, 1, "diverge"⟩]) 1 = some "s" := by
  decide

#print axioms find_append_none
#print axioms answer_unshadowed
#print axioms honest_of_unshadowed
end Raising
