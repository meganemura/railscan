import Body
open Body
namespace InitTail
-- Non-local exits excluded. Primitive operations are standard library contracts.
inductive Tail where
  | intersect (attrs : Option (List V)) (permitted : List V)
  | setter (base media extra : List V)
  | counts
  | exception

def Strings (xs : List V) := ∀ x ∈ xs, ∃ s, x = V.str s

def Inputs : Tail → Prop
  | .intersect attrs allowed => Strings allowed ∧ ∀ xs, attrs = some xs → Strings xs
  | .setter base media extra => Strings base ∧ Strings media ∧ Strings extra
  | _ => True

inductive Normal (self : V) : Tail → V → Prop
  | intersect (attrs allowed result)
      (subset : ∀ x, x ∈ result → x ∈ (attrs.getD allowed)) :
      Normal self (.intersect attrs allowed) (.array result)
  | setter (base media extra) (_ignored : V) : Normal self (.setter base media extra) (.array (base ++ media ++ extra))
  | counts : Normal self .counts (.hash false [])
  | exception : Normal self .exception self

inductive Result where
  | strings | emptyHash | receiver

def infer : Tail → Result
  | .setter .. | .intersect .. => .strings
  | .counts => .emptyHash
  | .exception => .receiver

def Holds (self : V) : Result → V → Prop
  | .strings, .array xs => ∀ x ∈ xs, ∃ s, x = .str s
  | .emptyHash, .hash false [] => True
  | .receiver, v => v = self
  | _, _ => False

theorem sound {self t v} (inputs : Inputs t) (h : Normal self t v) : Holds self (infer t) v := by
  cases h with
  | intersect attrs allowed result subset =>
    obtain ⟨ha,hx⟩ := inputs
    intro x hm
    have mem := subset x hm
    cases attrs with
    | none => exact ha x mem
    | some xs => exact hx xs rfl x mem
  | setter base media extra ignored =>
    obtain ⟨a,b,c⟩ := inputs
    intro x hm
    rcases List.mem_append.mp hm with h | h
    · rcases List.mem_append.mp h with h' | h'
      · exact a x h'
      · exact b x h'
    · exact c x h
  | counts => trivial
  | exception => rfl
#print axioms sound
end InitTail
