import Body
open Body
namespace InitRead

def ctor (f a : String) : Expr :=
  .node "seq" "" [.node "put" f [.node "get" a []]]

def reader (f : String) : Expr := .node "seq" "" [.node "field" f []]

theorem assigned {w n s v post f a} (h : run w n (ctor f a) s = (.normal v,post)) :
    v = read s.locals a ∧ read post.heap f = v := by
  match n with
  | 0 | 1 | 2 => change (Outcome.unknown,s) = _ at h; cases h
  | _+3 =>
    change (Outcome.normal (read s.locals a),{s with heap := write s.heap f (read s.locals a)}) = _ at h
    cases h
    exact ⟨rfl, by simp [Body.read, Body.write]⟩

theorem composed {w n s v post f a w' m later r last} {P : V → Prop}
    (input : P (read s.locals a))
    (init : run w n (ctor f a) s = (.normal v,post))
    (stable : read later.heap f = read post.heap f)
    (get : run w' m (reader f) later = (.normal r,last)) :
    P v ∧ P r ∧ r = v ∧ last = later := by
  obtain ⟨eq,stored⟩ := assigned init
  match m with
  | 0 | 1 => change (Outcome.unknown,later) = _ at get; cases get
  | _+2 =>
    change (Outcome.normal (read later.heap f),later) = _ at get
    cases get
    rw [stable,stored,eq]
    exact ⟨input,input,rfl,rfl⟩
#print axioms composed
end InitRead
