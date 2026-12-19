import Std
namespace Highlight
inductive Value where
  | text (s : String)
  | null
  | other

def allowed : Value → Prop
  | .text _ | .null => True
  | .other => False

-- Observable normal paths; sanitize may see either nullable input.
inductive Run (sanitize : Value → Value → Prop) :
    Value → Value → List Value → Value → Prop where
  | skip : Run sanitize c q [] c
  | format : sanitize intermediate result →
      Run sanitize c (.text s) [.text s] result

theorem bound {sanitize : Value → Value → Prop} (hc : allowed c)
    (api : ∀ a b, sanitize a b → allowed b)
    (h : Run sanitize c q calls v) :
    allowed v ∧ ∀ a ∈ calls, ∃ s, a = .text s := by
  cases h with
  | skip => exact ⟨hc, by simp⟩
  | format h => exact ⟨api _ _ h, by simp⟩

example (sanitize : Value → Value → Prop) :
    Run sanitize .null .null [] .null := .skip
#print axioms bound
end Highlight
