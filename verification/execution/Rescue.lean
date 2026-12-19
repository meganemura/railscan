import Reassigned
open Body
namespace Rescue

theorem first (go : Expr → M V) (w : World) (ex : V) (k : String) (pattern : Expr)
    (rest : List Expr) (s t u : State) (cls result : V)
    (readClass : (go pattern).run s = (.ok cls,t))
    (accept : (invoke w k cls [ex]).run t = (.ok result,u))
    (yes : truthy result = true) :
    (catches go w ex (.node "matchError" k [pattern] :: rest)).run s = (.ok true,u) := by
  rw [catches,Reassigned.step,readClass]
  simp only
  rw [Reassigned.step,accept]
  simp [yes]
  rfl

theorem selected (go : Expr → M V) (w : World) (ex : V) (action test : Expr)
    (tests rest : List Expr) (s t : State) (key : String)
    (named : key.isEmpty = false)
    (hit : (catches go w ex (test::tests)).run s = (.ok true,t)) :
    (handle go w ex (.node "handler" key (action::test::tests) :: rest)).run s =
      (go action).run {t with locals := write t.locals key ex} := by
  rw [handle]
  simp [named]
  rw [Reassigned.step,hit]
  rfl

theorem skip (go : Expr → M V) (w : World) (ex : V) (action test : Expr)
    (tests rest : List Expr) (s t : State) (key : String)
    (miss : (catches go w ex (test::tests)).run s = (.ok false,t)) :
    (handle go w ex (.node "handler" key (action::test::tests) :: rest)).run s =
      (handle go w ex rest).run t := by
  rw [handle]
  simp
  rw [Reassigned.step,miss]
  rfl
#print axioms first
#print axioms selected
#print axioms skip
end Rescue
