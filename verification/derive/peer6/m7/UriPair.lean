import Body
open Body
namespace UriPair
def fields : List Expr :=
  [.node "localSlot" "registered_uri" [],.node "localSlot" "presented_uri" []]

theorem pair (s : State) (x y : V) :
    ∃ post, scatter fields [x,y] s = some post ∧
      post.locals.lookup "registered_uri" = some x ∧
      post.locals.lookup "presented_uri" = some y ∧ post.heap = s.heap := by
  refine ⟨_, rfl, ?_, ?_, rfl⟩ <;> simp +decide [write,List.lookup]

theorem step (m : M α) (f : α → M β) (s : State) :
    ((m >>= f).run s) = (ExceptT.bindCont f (m.run s).1).run (m.run s).2 := rfl

theorem rescued (go : Expr → M V) (w : World) (ex : V) (act test : Expr)
    (s t u : State)
    (matched : (catches go w ex [test]).run s = (.ok true,t))
    (action : (go act).run t = (.ok (.bool false),u)) :
    (handle go w ex [.node "handler" "" [act,test]]).run s = (.ok (.bool false),u) := by
  rw [handle]
  simp
  rw [step,matched]
  exact action

theorem validated {xs : List V} {safe : V → Bool} (guard : ∀ x, safe x = true → ∃ s, x = .str s)
    (ok : xs.all safe = true) (member : x ∈ xs) : ∃ s, x = .str s :=
  guard x (List.all_eq_true.mp ok x member)
#print axioms pair
#print axioms rescued
#print axioms validated
end UriPair
