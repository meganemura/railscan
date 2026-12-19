namespace JoinReturn
inductive V where
  | yes | no | absent | text | other
  deriving DecidableEq

def boolVal (x : V) := x = .yes ∨ x = .no
def optionalText (x : V) := x = .text ∨ x = .absent

def conjunction (a b c : V) :=
  if a = .no ∨ a = .absent then a else
  if b = .no ∨ b = .absent then b else c

theorem boolean (first : boolVal a) (negated : boolVal b) (last : boolVal c) :
    boolVal (conjunction a b c) := by
  unfold conjunction
  split
  · exact first
  · split
    · exact negated
    · exact last

example : ¬boolVal (conjunction .absent .yes .yes) := by
  simp [boolVal,conjunction]

theorem passthrough (present : Bool) (input : optionalText content)
    (stable : localValue = content) (api : optionalText sanitized) :
    optionalText (if present then sanitized else localValue) := by
  cases present <;> simp [stable,input,api]

#print axioms boolean
#print axioms passthrough
end JoinReturn
