import Terminal
import Translation
import TokenCache
open Body TokenCache
namespace GuardSite

def pair (k l : String) : Expr :=
  .node "call" l [.node "call" k [.node "self" "" []]]

def guard (a b c d e f : String) : Expr :=
  .node "seq" "" [.node "or" "" [pair a b, .node "seq" "" [
    .node "and" "" [pair c d,pair e f]]]]

theorem pairRun {w : World} {s : State}
    (fst : w.send a w.self [] s.heap = some (.ok x,h))
    (snd : w.send b x [] h = some (.ok y,t)) :
    (eval w (n+3) (pair a b)).run s = (.ok y,{s with heap:=t}) := by
  change (finish (w.send a w.self [] s.heap) >>= fun z => invoke w b z []).run s = _
  rw [Terminal.step,fst]
  change (finish (w.send b x [] h)).run {s with heap:=h} = _
  rw [snd]
  rfl

def session : Mode → Bool | .session => true | _ => false
def oauth : Mode → Bool | .oauth => true | _ => false

theorem guarded {w : World} {s : State} {n : Nat}
    (ok : Translation.same tree (guard a b c d e f) = true)
    (state : Reach mode cache)
    (first : w.send a w.self [] s.heap = some (.ok x,h))
    (test : w.send b x [] h = some (.ok (.bool (session mode)),i))
    (second : w.send c w.self [] i = some (.ok z,j))
    (test₂ : w.send d z [] j = some (.ok (.bool (oauth mode)),k))
    (hit : mode = .oauth → ∀ t, fetch cache db = some t →
       ∃ l, w.send e w.self [] k = some (.ok (.obj t),l) ∧
             ∃ r u, w.send f (.obj t) [] l = some (.ok (.bool r),u)) :
    ∃ r post, (eval w (n+7) tree).run s = (.ok (.bool r),post) := by
  rw [(Translation.exactTree _ _).mp ok]
  change ∃ r post, (eval w (n+5) (pair a b) >>= fun v =>
    if truthy v == true then pure v else
      eval w (n+3) (pair c d) >>= fun y =>
        if truthy y == false then pure y else eval w (n+3) (pair e f)).run s = _
  rw [Terminal.step,pairRun first test]
  cases mode with
  | session => exact ⟨true,_,rfl⟩
  | initial | api | oauth =>
    simp only [session,show (truthy (.bool false) == true) = false from rfl, Bool.false_eq_true,ite_false]
    rw [Terminal.step,pairRun (s:={s with heap:=i}) second test₂]
    first
    | exact ⟨false,_,rfl⟩
    | obtain ⟨t,all⟩ := receiver state
      obtain ⟨l,found,r,u,admin⟩ := hit rfl t (all db)
      exact ⟨r,_,pairRun (s:={s with heap:=k}) found admin⟩
#print axioms guarded
end GuardSite

namespace GuardSite
def target :=
  let sha := "49b593a56cb1bfe69adce50c7d749aaac76cc687db4e57b05254ae8ac5161755:"
  guard (sha ++ "4263:4279:authenticated_by:0") (sha ++ "4263:4288:session?:1")
    (sha ++ "4293:4309:authenticated_by:2") (sha ++ "4293:4322:oauth_token?:3")
    (sha ++ "4326:4353:find_access_token_by_header:4") (sha ++ "4326:4360:admin?:5")

def check (src : Translation.Source) (ir : Expr) :=
  Translation.full src ir && Translation.same ir target

theorem transport (h : check src ir = true)
    (ev : (eval w fuel ir).run s = (.ok (.bool r),post)) :
    Translation.observe w fuel src s = (.normal (.bool r),post) := by
  have ok : Allows w fuel ir s (.normal (.bool r)) post :=
    ⟨by unfold run; rw [ev], by simp⟩
  exact ((Translation.fullBridge w fuel src ir (Bool.and_eq_true _ _ |>.mp h).1 s post _).mp ok).1

#print axioms transport
end GuardSite
