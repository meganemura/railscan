import LastEach
import TailExit
open Body LastEach
namespace Counter
def world : World where
  self := .obj 0
  permits _ _ := true
  standardError _ := none
  rollback _ := none
  send _ r args h := match r,args with
    | .num i,[.num j] => some (.ok (.num (i+j)),h)
    | _,_ => none

def inc (k : String) : Expr := .node "seq" "" [
  .node "let" "x" [.node "call" k [.node "get" "x" [],.node "int" "1" []]]]
def tree (e k : String) : Expr := .node "seq" "" [
  .node "let" "x" [.node "int" "0" []],
  .node "each" e [.node "get" "xs" [],.node "bind" "v" [],inc k],
  .node "get" "x" []]
def state (all : List V) (i : Int) : State :=
  {locals := [("x",.num i),("xs",.array all)]}

theorem tick (all : List V) (i : Int) (v : V) (k : String) :
    (yieldOne (eval world 10) "v" v (inc k)).run (state all i) =
      (.ok (.ok (.num (i+1))),state all (i+1)) := by rfl

theorem count (all xs : List V) (i : Int) (k : String) :
    (loop (eval world 10) "v" (inc k) xs).run (state all i) =
      (.ok (none,[]),state all (i+xs.length)) := by
  induction xs generalizing i with
  | nil => simp [loop]; rfl
  | cons v vs ih =>
    simp [loop]
    rw [step,tick]
    rw [show i + (↑vs.length + 1) = i + 1 + ↑vs.length by omega]
    exact ih (i+1)

theorem iter (xs : List V) (e k : String) :
    (block (eval world 10) world "each" e (.array xs) "v" (inc k)).run (state xs 0) =
    (.ok (.array xs),state xs xs.length) := by
  rw [← walk,expose _ _ _ _ _ _ (by rfl),step,count]
  simp
  rfl

def initial (xs : List V) : State := {locals := [("xs",.array xs)]}

theorem result (xs : List V) (e k : String) :
    Allows world 12 (tree e k) (initial xs) (.normal (.num xs.length)) (state xs xs.length) := by
  refine ⟨?_,by simp⟩
  have h : (eval world 12 (tree e k)).run (initial xs) =
      (.ok (.num xs.length),state xs xs.length) := by
    have each : (eval world 11 (.node "each" e [.node "get" "xs" [],.node "bind" "v" [],inc k])).run (state xs 0) = (.ok (.array xs),state xs xs.length) := iter xs e k
    have split : eval world 12 (tree e k) = (TailExit.sequence (eval world 11) [.node "let" "x" [.node "int" "0" []],.node "each" e [.node "get" "xs" [],.node "bind" "v" [],inc k]] >>= fun _ => eval world 11 (.node "get" "x" [])) := TailExit.splitSeq world 11 [_,_] _
    rw [split]
    have pair : (TailExit.sequence (eval world 11) [.node "let" "x" [.node "int" "0" []],.node "each" e [.node "get" "xs" [],.node "bind" "v" [],inc k]]).run (initial xs) = (.ok (.array xs),state xs xs.length) := by
      have eq := TailExit.snoc (eval world 11) [.node "let" "x" [.node "int" "0" []]] (.node "each" e [.node "get" "xs" [],.node "bind" "v" [],inc k])
      simp only [List.cons_append,List.nil_append] at eq
      rw [eq,step]
      exact each
    rw [step,pair]
    rfl
  unfold run
  rw [h]
#print axioms result
end Counter
