import Body
open Body
namespace EachExit

def sample (key : String) : Expr :=
  .node "seq" "" [
    .node "let" "x" [.node "nil" "" []],
    .node "each" key [.node "get" "xs" [],.node "bind" "v" [],
      .node "seq" "" [.node "let" "x" [.node "get" "v" []]]],
    .node "get" "x" []]

def start (xs : List V) : State := {locals := [("xs",.array xs)]}
def finish (xs : List V) (v : V) : State := {locals := [("x",v),("xs",.array xs)]}

-- The sole permits query in sample is for Array#each.
-- No external send can supply a successful value.
def arrays : World where
  self := .obj 0
  permits _ _ := true
  send _ _ _ _ := none
  standardError _ := none
  rollback _ := none

theorem empty (key : String) (n : Nat) :
    Allows arrays (n+5) (sample key) (start []) (.normal .null) (finish [] .null) :=
  ⟨rfl, by simp⟩

theorem one (key : String) (v : V) (n : Nat) :
    Allows arrays (n+5) (sample key) (start [v]) (.normal v) (finish [v] v) :=
  ⟨rfl, by simp⟩

theorem two (key : String) (v z : V) (n : Nat) :
    Allows arrays (n+5) (sample key) (start [v,z]) (.normal z) (finish [v,z] z) :=
  ⟨rfl, by simp⟩

theorem refute (key : String) (n : Nat) :
    ¬ (∀ xs v t, Allows arrays (n+5) (sample key) (start xs) (.normal v) t → v = .null) := by
  intro h
  cases h _ _ _ (one key (.num 0) n)
#print axioms empty
#print axioms one
#print axioms two
#print axioms refute
end EachExit
