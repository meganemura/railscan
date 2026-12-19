import Body
open Body
namespace Param
def getter (k : String) : Expr :=
  .node "seq" "" [.node "call" k [.node "self" "" []]]

def fits (v : V) := v = .null ∨ ∃ x, v = .str x

def observe (s : State) : Option (Except V V × Body.Map) → Outcome × State
  | none => (.unknown,s)
  | some (.ok v,h) => (.normal v,{s with heap := h})
  | some (.error e,h) => (.raised e,{s with heap := h})

theorem reduction (w : World) (k : String) (s : State) (fuel : Nat) :
    run w (fuel+3) (getter k) s = observe s (w.send k w.self [] s.heap) := by
  simp [run,getter,eval,invoke,show "call".endsWith "setter" = false by decide]
  have eq : ((do let x ← get; finish (w.send k w.self [] x.heap) : Body.M V).run s) =
      (finish (w.send k w.self [] s.heap)).run s := rfl
  rw [eq]
  cases w.send k w.self [] s.heap with
  | none => rfl
  | some p => rcases p with ⟨v,h⟩; cases v <;> rfl

def contract (w : World) (k : String) (s : State) :=
  ∀ v h, w.send k w.self [] s.heap = some (.ok v,h) → fits v

theorem sound {w k s v post fuel}
    (getterType : contract w k s)
    (normal : Allows w fuel (getter k) s (.normal v) post) :
    fits v ∧ post.locals = s.locals ∧
    w.send k w.self [] s.heap = some (.ok v,post.heap) := by
  have eq := normal.1
  match fuel with
  | 0 | 1 | 2 =>
    change (Outcome.unknown,s) = (Outcome.normal v,post) at eq
    cases eq
  | n+3 =>
    rw [reduction] at eq
    cases h : w.send k w.self [] s.heap with
    | none => simp [h,observe] at eq
    | some p =>
      rcases p with ⟨o,heap⟩
      cases o with
      | error => simp [h,observe] at eq
      | ok x =>
        simp [h,observe] at eq
        obtain ⟨rfl,rfl⟩ := eq
        exact ⟨getterType _ _ h,rfl,rfl⟩

theorem unsaved {w : World} {s : State} {k : String}
    (missing : w.send k w.self [] s.heap = some (.ok .null,s.heap)) :
    Allows w 3 (getter k) s (.normal .null) s ∧ ¬ ∃ x, V.null = .str x := by
  have step := reduction w k s 0
  rw [missing] at step
  exact ⟨⟨step,by simp⟩,by simp⟩
end Param
#print axioms Param.sound
#print axioms Param.unsaved

namespace Param
def site : Expr → Option String
  | .node "seq" "" [.node "call" k [.node "self" "" []]] => some k
  | _ => none

theorem shape {e k} (h : site e = some k) : e = getter k := by
  unfold site at h
  split at h
  · cases h; rfl
  · cases h

structure Certificate where
  ir : Expr
  key : String
  signature : String
deriving Lean.FromJson

def accepts (c : Certificate) : Bool :=
  site c.ir == some c.key && c.signature == "() -> (::String | nil)"

theorem linked {w s v post fuel c}
    (ok : accepts c = true) (h : contract w c.key s)
    (out : Allows w fuel c.ir s (.normal v) post) :
    c.signature = "() -> (::String | nil)" ∧ fits v := by
  simp [accepts] at ok
  rw [shape ok.1] at out
  exact ⟨ok.2,(sound h out).1⟩
end Param
#print axioms Param.linked

