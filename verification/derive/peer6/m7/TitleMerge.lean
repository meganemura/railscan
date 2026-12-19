import Body
open Body
namespace TitleMerge
def scalar : V → Prop
  | .null | .str _ | .bool _ | .num _ => True
  | _ => False

def shape (d : String) (xs : List V) :=
  xs = [.sym "title", .str d] ∨
  ∃ x, scalar x ∧ xs = [.sym "title", .str d, .str "title", x]

theorem merged (d : String) (extra : List V)
    (allowed : extra = [] ∨ ∃ v, scalar v ∧ extra = [.str "title",v]) :
    ∃ out, mergePairs [.sym "title",.str d] extra = some out ∧ shape d out := by
  rcases allowed with rfl | ⟨v,h,rfl⟩
  · exact ⟨_, rfl, .inl rfl⟩
  · exact ⟨_, rfl, .inr ⟨v,h,rfl⟩⟩

def narrow (v : V) := v = .null ∨ ∃ s, v = .str s
example : scalar (.num 7) ∧ ¬ narrow (.num 7) := by simp [scalar,narrow]
#print axioms merged
end TitleMerge
