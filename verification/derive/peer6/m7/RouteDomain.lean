namespace RouteDomain

-- Normal partial correctness of each consumer on a proposed input.
-- No claim that every caller supplies the proposal.
variable {X S V : Type}
def Accepts (call : X → S → V → S → Prop) (post : V → Prop) (x : X) :=
  ∀ s v t, call x s v t → post v

inductive Render (url : X → S → V → S → Prop)
    (tag : V → S → V → S → Prop) (x : X) : S → V → S → Prop where
  | done : url x s u t → tag u t v z → Render url tag x s v z

theorem admissible {url tag} {input : X → Prop} {text safe : V → Prop}
    (routes : ∀ x, input x → Accepts (S:=S) url text x)
    (tags : ∀ u, text u → Accepts tag safe u) :
    ∀ x, input x → Accepts (Render url tag) safe x := by
  intro x hx s v t run
  cases run with
  | done route finish => exact tags _ (routes x hx _ _ _ route) _ _ _ finish

-- A second caller may pass a route key rather than a record.
inductive Arg where
  | book | slug
  deriving DecidableEq

def route (_ : Arg) (_ : Unit) (u : String) (_ : Unit) := u = "path"
def output (u : String) (_ : Unit) (v : String) (_ : Unit) := v = u

example : Accepts route (· = "path") .book ∧
    Render route output .slug () "path" () ∧ Arg.slug ≠ .book :=
  ⟨fun _ _ _ h => h,.done (u:="path") (t:=()) rfl rfl,by decide⟩
#print axioms admissible
end RouteDomain
