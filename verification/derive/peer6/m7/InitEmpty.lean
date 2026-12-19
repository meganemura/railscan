import Body
open Body
namespace InitEmpty

def ctor (a b c : String) : Expr := .node "seq" "" [
  .node "put" a [.node "hash" "" []],
  .node "put" b [.node "array" "" []],
  .node "put" c [.node "array" "" []]]

def after (s : State) (a b c : String) : State :=
  {s with heap := write (write (write s.heap a (.hash false [])) b (.array [])) c (.array [])}

theorem exactRun {w n s v post a b c} (h : run w n (ctor a b c) s = (.normal v,post)) :
    v = .array [] ∧ post = after s a b c := by
  match n with
  | 0 | 1 | 2 => change (Outcome.unknown,s) = _ at h; cases h
  | _+3 =>
    change (Outcome.normal (.array []),after s a b c) = _ at h
    cases h
    exact ⟨rfl,rfl⟩

theorem atExit {w n s v post}
    (h : run w n (ctor "@documents" "@connections" "@unreachable_addresses") s = (.normal v,post)) :
    v = .array [] ∧ Body.read post.heap "@unreachable_addresses" = v ∧
    Body.read post.heap "@documents" = .hash false [] ∧
    Body.read post.heap "@connections" = .array [] := by
  obtain ⟨rfl,rfl⟩ := exactRun h
  exact ⟨rfl,rfl,rfl,rfl⟩

#print axioms atExit
end InitEmpty
