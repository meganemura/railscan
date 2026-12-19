import More
open Body
namespace Cleanup

def scope (work cleanup : M V) : M V := do
  let out ← capture work
  let _ ← cleanup
  resume out

theorem model (w n k x z) :
    eval w (n+1) (.node "ensure" k [x,z]) = scope (eval w n x) (eval w n z) := by
  rfl

theorem effect {work cleanup : M V} {s t out}
    (first : work.run s = (out,t))
    (known : out ≠ .error .unknown) :
    (scope work cleanup).run s =
      match cleanup.run t with
      | (.ok _,u) => (out,u)
      | (.error e,u) => (.error e,u) := by
  unfold scope
  rw [Terminal.step, Terminal.captureRun, first]
  cases out with
  | ok v => simp only; rw [Terminal.step]; cases cleanup.run t with
    | mk a u => cases a <;> rfl
  | error e =>
    cases e <;> first | exact False.elim (known rfl) | skip
    all_goals
      simp only
      rw [Terminal.step]
      cases cleanup.run t with
      | mk a u => cases a <;> rfl

theorem unavailable {work cleanup : M V} {s t}
    (miss : work.run s = (.error .unknown,t)) :
    (scope work cleanup).run s = (.error .unknown,t) := by
  unfold scope
  rw [Terminal.step, Terminal.captureRun, miss]
#print axioms effect
#print axioms unavailable
end Cleanup
