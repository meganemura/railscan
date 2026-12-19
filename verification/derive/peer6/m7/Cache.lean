import Body
open Body
namespace Cache
def periods : Expr :=
  .node "seq" "" [.node "or" "" [.node "field" "@periods" [],
    .node "put" "@periods" [.node "array" ""
      (["1d","2d","3d","1w","1m"].map fun x => .node "str" x [])]]]
def fresh : V := .array (["1d","2d","3d","1w","1m"].map V.str)

def strings (v : V) := ∃ xs : List String, v = .array (xs.map V.str)

def rhs : Expr := .node "put" "@periods" [.node "array" ""
  (["1d","2d","3d","1w","1m"].map fun x => .node "str" x [])]
def finish (m : M V) (initial : State) :=
  let (out,s) := m.run initial
  match out with
  | .ok v | .error (.ret v) => (Outcome.normal v,s)
  | .error (.raised e) => (.raised e,s)
  | _ => (.unknown,s)

theorem reduce (w : World) (s : State) (n : Nat) :
    run w (n+3) periods s =
      if truthy (read s.heap "@periods") then (.normal (read s.heap "@periods"),s)
      else run w (n+1) rhs s := by
  have eq : run w (n+3) periods s =
      finish (if (truthy (read s.heap "@periods") == true) then
        pure (read s.heap "@periods") else eval w (n+1) rhs) s := by rfl
  rw [eq]
  cases truthy (read s.heap "@periods") <;> rfl

theorem bound (valid : truthy (read s.heap "@periods") = true → strings (read s.heap "@periods"))
    (normal : Allows w fuel periods s (.normal v) post) :
    strings v ∧ read post.heap "@periods" = v := by
  have h := normal.1
  match fuel with
  | 0 | 1 | 2 =>
    change (Outcome.unknown,s) = (Outcome.normal v,post) at h
    cases h
  | n+3 =>
    rw [reduce] at h
    split at h
    · rename_i hit
      cases h
      exact ⟨valid hit,rfl⟩
    · match n with
      | 0 | 1 =>
        change (Outcome.unknown,s) = (Outcome.normal v,post) at h
        cases h
      | _+2 =>
        change (Outcome.normal fresh,{s with heap := write s.heap "@periods" fresh}) =
          (Outcome.normal v,post) at h
        cases h
        exact ⟨⟨["1d","2d","3d","1w","1m"],rfl⟩,rfl⟩

theorem stale (w : World) : ∃ s v, Allows w 3 periods s (.normal v) s ∧ ¬ strings v := by
  refine ⟨⟨[],[("@periods",.num 1)]⟩,.num 1,⟨rfl,by simp⟩,?_⟩
  simp [strings]
#print axioms bound
#print axioms stale
end Cache
