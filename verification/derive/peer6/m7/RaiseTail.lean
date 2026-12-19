import ExitContract
open Body TailExit ExitContract
namespace RaiseTail

theorem noNormal {w : World} (permit : w.permits k w.self = true)
    (arg : Early (eval w n x) s (fun _ => False)) :
    Bound w (n+1) (.node "raise" k [x]) s (fun _ => False) := by
  intro v t normal
  have shape : eval w (n+1) (.node "raise" k [x]) = (do
      unless w.permits k w.self do throw Exit.unknown
      throw (.raised (← eval w n x))) := rfl
  rw [permit] at shape
  have eq := normal.1
  unfold run at eq
  change eval w (n+1) (.node "raise" k [x]) =
    (eval w n x >>= fun y => throw (.raised y)) at shape
  rw [shape,Terminal.step] at eq
  cases h : (eval w n x).run s with
  | mk a u =>
    rw [h] at eq
    cases a with
    | ok => cases eq
    | error e =>
      cases e with
      | ret y => exact arg y u h
      | _ => cases eq

theorem seq {w : World} (permit : w.permits k w.self = true)
    (pre : Early (sequence (eval w (n+1)) xs) s (fun _ => False))
    (arg : ∀ y u, (sequence (eval w (n+1)) xs).run s = (.ok y,u) →
      Early (eval w n x) u (fun _ => False)) :
    Bound w (n+2) (.node "seq" "" (xs ++ [.node "raise" k [x]])) s (fun _ => False) :=
  seqBound pre fun y u h => noNormal permit (arg y u h)

theorem earlyArg {w : World} (permit : w.permits k w.self = true) (s : State) :
    run w 3 (.node "raise" k [nilReturn]) s = (.normal .null,s) := by
  have shape : eval w 3 (.node "raise" k [nilReturn]) = (do
      unless w.permits k w.self do throw Exit.unknown
      throw (.raised (← eval w 2 nilReturn))) := rfl
  rw [permit] at shape
  unfold run
  rw [shape]
  rfl
#print axioms seq
#print axioms earlyArg
end RaiseTail

namespace RaiseTail
def construct (c m msg : String) : Expr :=
  .node "call" m [.node "constant" c [], .node "str" msg []]

theorem noRetConstruct (w : World) (s : State) (n : Nat) (c m msg : String) :
    Early (eval w n (construct c m msg)) s (fun _ => False) := by
  intro v t h
  match n with
  | 0 | 1 => cases h
  | fuel+2 =>
    change ((do
      let r ← finish (w.send c w.self [] s.heap)
      invoke w m r [.str msg] : M V).run s) = _ at h
    rw [Terminal.step] at h
    cases eq : w.send c w.self [] s.heap with
    | none => rw [eq] at h; cases h
    | some pair =>
      rw [eq] at h
      obtain ⟨result,heap⟩ := pair
      cases result with
      | error => cases h
      | ok r =>
        change (finish (w.send m r [.str msg] heap)).run {s with heap := heap} = _ at h
        cases eq2 : w.send m r [.str msg] heap with
        | none => rw [eq2] at h; cases h
        | some pair =>
          rw [eq2] at h
          obtain ⟨answer,last⟩ := pair
          cases answer <;> cases h

theorem single {w : World} (permit : w.permits k w.self = true)
    (c m msg : String) (n : Nat) (s : State) :
    Bound w n (.node "seq" "" [.node "raise" k [construct c m msg]]) s (fun _ => False) := by
  match n with
  | 0 | 1 => intro v t h; cases h.1
  | fuel+2 => exact noNormal permit (noRetConstruct w s fuel c m msg)
#print axioms single
end RaiseTail
