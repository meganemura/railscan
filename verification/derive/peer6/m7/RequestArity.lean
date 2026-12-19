namespace RequestArity
inductive Val where
  | text | missing | falsity | methodObj | other
  deriving DecidableEq

def truth (v : Val) := v != .missing && v != .falsity
def fallback (left right : Val) := if truth left then left else right

-- check_method returns its argument unchanged on normal completion.
def zero (cached overrideHeader requestHeader : Val) :=
  fallback cached (fallback overrideHeader requestHeader)

theorem rack {cached h : Val} (cache : cached = .missing ∨ cached = .text)
    (override : h = .missing ∨ h = .text) :
    zero cached h .text = .text := by
  rcases cache with rfl|rfl <;> rcases override with rfl|rfl <;> rfl

example : zero .missing .missing .missing = .missing := rfl
example : zero .missing .missing .falsity = .falsity := rfl
#print axioms rack
end RequestArity

namespace RequestArity
inductive Returns (cached h req : Val) : Nat → Val → Prop where
  | http : Returns cached h req 0 (zero cached h req)
  | reflect : Returns cached h req 1 .methodObj

theorem splitResult {cached h : Val}
    (cache : cached = .missing ∨ cached = .text)
    (override : h = .missing ∨ h = .text)
    (ret : Returns cached h .text n v) :
    (n = 0 ∧ v = .text) ∨ (n = 1 ∧ v = .methodObj) := by
  cases ret with
  | http => exact .inl ⟨rfl,rack cache override⟩
  | reflect => exact .inr ⟨rfl,rfl⟩
#print axioms splitResult
end RequestArity

namespace RequestArity
def cacheable (c : Val) := c = .missing ∨ c = .text

inductive History : Val → Prop where
  | fresh : History .missing
  | lookup : History c → cacheable h → History (zero c h .text)
  | unchanged : History c → History c

theorem invariant (past : History c) : cacheable c := by
  induction past with
  | fresh => exact .inl rfl
  | lookup _ h ih => exact .inr (rack ih h)
  | unchanged _ ih => exact ih

def emit : Nat → Option String
  | 0 => some "::String"
  | 1 => some "::Method"
  | _ => none

def denotes (ty : String) (v : Val) :=
  (ty = "::String" ∧ v = .text) ∨ (ty = "::Method" ∧ v = .methodObj)

theorem generated (past : History c) (override : cacheable h)
    (ret : Returns c h .text n v) (ok : emit n = some ty) :
    denotes ty v := by
  rcases splitResult (invariant past) override ret with ⟨rfl,rfl⟩ | ⟨rfl,rfl⟩
  · cases ok; exact .inl ⟨rfl,rfl⟩
  · cases ok; exact .inr ⟨rfl,rfl⟩

theorem oneIndependent (ret : Returns c h req 1 v) : v = .methodObj := by
  cases ret
  rfl

#print axioms generated
#print axioms oneIndependent
end RequestArity

open RequestArity
def main (args : List String) : IO Unit := do
  let some a := emit 0 | throw (IO.userError "empty")
  let some b := emit 1 | throw (IO.userError "reflect")
  IO.FS.writeFile args.head! s!"module ::ActionDispatch\nend\nclass ::ActionDispatch::Request\n  def method: () -> {a}\n            | (::String | ::Symbol) -> {b}\nend\n"
