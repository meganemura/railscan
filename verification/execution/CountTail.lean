import TailExit
open Body TailExit
namespace CountTail

theorem sent {w n xs k r args s v t}
    (ok : Allows w (n+2) (.node "seq" "" (xs ++ [.node "call" k (r::args)])) s (.normal v) t)
    (continues : ∀ z u, (sequence (eval w (n+1)) xs).run s ≠ (.error (.ret z),u))
    (inputs : ∀ u, Terminal.NoRet w u r args) :
    ∃ recv argv h, w.send k recv argv h = some (.ok v,t.heap) := by
  rcases lastStep ok with early | ⟨x,u,_,last⟩
  · exact False.elim (continues v t early)
  have direct : Allows w (n+2) (Terminal.direct k r args) u (.normal v) t := last
  rcases TailExit.call direct with early | ⟨recv,argv,a,_,h⟩
  · exact False.elim (inputs u n v t early)
  · exact ⟨recv,argv,a.heap,h⟩
#print axioms sent
end CountTail
