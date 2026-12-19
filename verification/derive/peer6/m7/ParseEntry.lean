namespace ParseEntry
variable {V : Type}
inductive Input (parse : V → Prop) : String → V → Prop where
  | toSection : parse v → Input parse "load_section" v
  | page : parse v → Input parse "load_markdown_page" v

theorem argument {parse parsed : V → Prop} (ctor : ∀ x, parse x → parsed x)
    (call : Input parse name v) : parsed v := by
  cases call with
  | toSection h | page h => exact ctor _ h
#print axioms argument
end ParseEntry
