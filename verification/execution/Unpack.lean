import Terminal
open Body
namespace Unpack

theorem array (w : World) (k : String) (targets : List Expr) (xs : List V)
    (s t : State) (allowed : w.permits ("slots:" ++ k) w.self = true)
    (writes : scatter targets xs s = some t) :
    (unpack w k targets (.array xs)).run s = (.ok (.array xs),t) := by
  unfold unpack
  simp [allowed]
  have g : (get : M State).run s = (.ok s,s) := rfl
  rw [Terminal.step,g]
  simp only
  rw [writes]
  rfl

theorem pair (s : State) (v : V) :
    scatter [.node "localSlot" "a" [],.node "fieldSlot" "@b" []] [v] s =
    some {locals := write s.locals "a" v,heap := write s.heap "@b" .null} := by
  have h : ("@b".startsWith "@" = true ∧ "@b".startsWith "@@" = false) := by decide +kernel
  simp [scatter,h.1,h.2]
  decide +kernel

theorem last (s : State) (v z : V) (rest : List V) :
    scatter [.node "localSlot" "a" [],.node "localSlot" "a" []] (v::z::rest) s =
    some {s with locals := write (write s.locals "a" v) "a" z} := rfl

theorem raised (w : World) (k : String) (targets : List Expr) (receiver : Nat)
    (s : State) (heap : Body.Map) (err : V)
    (failure : w.send k (.obj receiver) [] s.heap = some (.error err,heap)) :
    (unpack w k targets (.obj receiver)).run s =
    (.error (.raised err),{s with heap := heap}) := by
  unfold unpack
  simp only
  rw [Terminal.step,postRaise w k s (.obj receiver) [] err heap failure]

#print axioms array
#print axioms raised
#print axioms pair
#print axioms last
end Unpack
