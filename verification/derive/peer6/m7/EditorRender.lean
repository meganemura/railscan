import EditorOptions
namespace EditorRender
open EditorOptions
variable {S : Type}

-- Effects of capture are visible to both subsequent calls.
inductive ValueAt (capture : S → Val → S → Prop) :
    Bool → Val → S → Val → S → Prop where
  | absent : ValueAt capture false v s v s
  | supplied : v ≠ .nil → ValueAt capture true v s v s
  | block : capture s v t → ValueAt capture true .nil s v t

inductive TagRun (capture : S → Val → S → Prop)
    (hidden : Val → Val → S → Val → S → Prop)
    (content : S → Val → S → Prop) (plus : Val → Val → Val → Prop)
    (o : Options) (block : Bool) : S → Val → S → Prop where
  | done : ValueAt capture block o.value s v t →
    hidden o.name v t a u → content u b z → plus a b out →
    TagRun capture hidden content plus o block s out z

theorem live {capture : S → Val → S → Prop} {s v t}
    (run : ValueAt capture true .nil s v t) : capture s v t := by
  cases run with
  | supplied h => contradiction
  | block h => exact h

theorem bypass {capture : S → Val → S → Prop} {s v t input b}
    (present : input ≠ Val.nil)
    (run : ValueAt capture b input s v t) : v = input ∧ t = s := by
  cases run with
  | absent | supplied => exact ⟨rfl,rfl⟩
  | block => contradiction

theorem compose {o name value converted upload blob block s z result cap hidden content plus}
    (h : Accept o) (hn : Text name) (hv : Optional value) (hc : Optional converted)
    (hiddenTag : ∀ n v (t : S) a u, Text n → hidden n v t a u → Text a)
    (contentTag : ∀ (u : S) b z, content u b z → Text b)
    (concat : ∀ a b out, Text a → Text b → plus a b out → Text out)
    (run : TagRun cap hidden content plus (prepare o name value converted upload blob)
      block s result z) : Text result := by
  cases run with
  | done _ x y add =>
    have ready := prepared (upload:=upload) (blob:=blob) h hn hv hc
    exact concat _ _ _ (hiddenTag _ _ _ _ _ ready.1 x) (contentTag _ _ _ y) add

#print axioms compose
#print axioms live
#print axioms bypass
end EditorRender
