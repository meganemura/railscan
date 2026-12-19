import Body
open Body
namespace Keywords

theorem replace (k v old : V) (tail : List V) (eq : sameKey k k = true) :
    insertPair k v (k::old::tail) = some (k::v::tail) := by
  simp [insertPair,eq]

theorem after (k v old other : V) (tail : List V) (ne : sameKey other k = false) :
    insertPair k v (other::old::tail) =
      (insertPair k v tail).map (fun xs => other::old::xs) := by
  simp [insertPair,ne]

theorem overwrite (old new z : V) :
    mergePairs [.sym "a",old,.str "a",z] [.sym "a",new] =
      some [.sym "a",new,.str "a",z] := by
  simp [mergePairs,insertPair,sameKey]

theorem nilExpansion (s : State) (w : World) (k : String) :
    (expandHash w k .null).run s = (.ok [],s) := rfl

theorem conversionError (s : State) (w : World) (k : String) (id : Nat)
    (heap : Body.Map) (e : V) (err : w.send k (.obj id) [] s.heap = some (.error e,heap)) :
    (expandHash w k (.obj id)).run s = (.error (.raised e),{s with heap := heap}) := by
  unfold expandHash
  simp only
  change (ExceptT.bindCont (fun v : V => match v with
    | .hash _ xs => pure xs
    | _ => (throw Exit.unknown : M (List V)))
    ((invoke w k (.obj id) []).run s).1).run ((invoke w k (.obj id) []).run s).2 = _
  rw [postRaise w k s (.obj id) [] e heap err]
  rfl
#print axioms replace
#print axioms after
#print axioms overwrite
#print axioms nilExpansion
#print axioms conversionError
end Keywords
