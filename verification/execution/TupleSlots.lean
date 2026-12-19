import Body
open Body
namespace TupleSlots

def restore (names : List String) (saved post : Body.Map) : Body.Map :=
  saved.filter (fun p => names.contains p.1) ++ post.filter (fun p => !names.contains p.1)

theorem filtered (f : String → Bool) (m : Body.Map) (k : String) :
    (m.filter (fun p => f p.1)).lookup k = if f k then m.lookup k else none := by
  induction m with
  | nil => simp
  | cons p ps ih =>
    obtain ⟨name,value⟩ := p
    by_cases eq : k = name
    · subst name; cases h : f k <;> simp [List.lookup,h,ih]
    · cases h : f name <;> simp [List.lookup,h,ih,show (k == name) = false by simpa using eq]

theorem lookupAppend (a b : Body.Map) (k : String) :
    (a ++ b).lookup k = ((a.lookup k).or (b.lookup k)) := by
  induction a with
  | nil => rfl
  | cons p ps ih =>
    obtain ⟨name,value⟩ := p
    cases h : k == name <;> simp [List.lookup,h,ih]

theorem scope (names : List String) (saved post : Body.Map) (k : String) :
    (restore names saved post).lookup k =
      if names.contains k then saved.lookup k else post.lookup k := by
  unfold restore
  rw [lookupAppend,filtered,filtered (fun x => !names.contains x)]
  cases h : names.contains k <;> simp
#print axioms scope
end TupleSlots
