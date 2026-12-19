namespace RelationPath
variable {S V : Type}
abbrev Send (S V : Type) := String → S → V → S → V → Prop
inductive Path (send : Send S V) : List String → S → V → S → V → Prop where
  | done : Path send [] s x s x
  | step : send name s x t y → Path send rest t y u z → Path send (name::rest) s x u z

def Edge (send : Send S V) (name : String) (p q : V → Prop) :=
  ∀ s x t y, p x → send name s x t y → q y

inductive Typed (send : Send S V) : List String → (V → Prop) → (V → Prop) → Prop where
  | done : Typed send [] p p
  | step : Edge send name p q → Typed send rest q r → Typed send (name::rest) p r

theorem sound {send : Send S V} (d : Typed send names p q)
    (start : p x) (run : Path send names s x t y) : q y := by
  induction run generalizing p with
  | done => cases d; exact start
  | step call _ ih =>
    cases d with
    | step edge tail => exact ih tail (edge _ _ _ _ start call)

-- The leaves edge covers successful calls on the nullable parent domain.
-- An absent receiver with no normal dispatch contributes no result.
theorem siblings {send : Send S V} {leaf parent proxy rel : V → Prop}
    (book : Edge send "book" leaf parent) (leaves : Edge send "leaves" parent proxy)
    (active : Edge send "active" proxy rel) (ordered : Edge send "positioned" rel rel)
    (exclude : Edge send "excluding" rel rel) :
    Typed send ["book","leaves","active","positioned"] leaf rel ∧
    Typed send ["book","leaves","active","positioned","excluding"] leaf rel :=
  ⟨.step book (.step leaves (.step active (.step ordered .done))),
   .step book (.step leaves (.step active (.step ordered (.step exclude .done))))⟩

theorem books {send : Send S V} {user proxy rel : V → Prop}
    (assoc : Edge send "books" user proxy) (combine : Edge send "or" proxy rel)
    (unique : Edge send "distinct" rel rel) :
    Typed send ["books","or","distinct"] user rel :=
  .step assoc (.step combine (.step unique .done))
#print axioms sound
#print axioms siblings
#print axioms books
end RelationPath

namespace RelationPath
variable {S V : Type}
inductive Collect (send : Send S V) (name : String) : List V → S → List V → S → Prop where
  | empty : Collect send name [] s [] s
  | more : send name s x t y → Collect send name xs t ys u →
      Collect send name (x::xs) s (y::ys) u

theorem mapped {send : Send S V} (edge : Edge send name p q)
    (run : Collect send name xs s ys t) (args : ∀ x ∈ xs, p x) :
    ∀ y ∈ ys, q y := by
  induction run with
  | empty => simp
  | more call _ ih =>
    simp only [List.forall_mem_cons] at args ⊢
    exact ⟨edge _ _ _ _ args.1 call, ih args.2⟩
#print axioms mapped
end RelationPath
