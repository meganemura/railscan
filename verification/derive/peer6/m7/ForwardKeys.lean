import Body
open Body
namespace ForwardKeys
def allowed : V → Prop
  | .str _ | .bool _ => True
  | _ => False

def record (kw : Map) := (kw.map Prod.fst).Nodup ∧
  ∀ a ∈ kw, a.1 ≠ "value" ∧ allowed a.2

theorem absent (valid : record kw) : read kw "value" = .null := by
  induction kw with
  | nil => rfl
  | cons a rest ih =>
    obtain ⟨keys,all⟩ := valid
    have head := (all a (by simp)).1
    have tail := ih ⟨(List.nodup_cons.mp keys).2, fun b mem => all b (List.mem_cons_of_mem _ mem)⟩
    obtain ⟨key,x⟩ := a
    change key ≠ "value" at head
    have miss : ("value" == key) = false := by simp [Ne.symm head]
    simp only [Body.read,List.lookup,miss] at tail ⊢
    exact tail

def form (toolbar css : String) (required focus : Bool) : Map :=
  [("toolbar",.str toolbar),("required",.bool required),("autofocus",.bool focus),("class",.str css)]

theorem validForm : record (form toolbar css required focus) := by
  simp [record,form,allowed]

theorem collision :
    (∀ a ∈ ([("value",V.bool true)] : Map), allowed a.2) ∧
    read [("value",V.bool true)] "value" ≠ .null := by
  simp [allowed,Body.read]

def values (kw : Map) := V.hash true (kw.flatMap fun p => [.sym p.1,p.2])

theorem permuted (p : kw.Perm (form toolbar css req focus)) : record kw :=
  ⟨(p.map Prod.fst).nodup_iff.mpr validForm.1,fun a ha => validForm.2 a (p.mem_iff.mp ha)⟩

theorem forward {w : World} {receiver : V → Map → Prop}
    (order : kw.Perm (form toolbar css req focus))
    (input : receiver obj h)
    (edge : ∀ obj name kw result after, receiver obj h →
      read kw "value" = .null → (∀ a ∈ kw, allowed a.2) →
      w.send site template [obj,.sym name,values kw] h = some (.ok result,after) →
      ∃ s, result = .str s)
    (ok : w.send site template [obj,.sym "body",values kw] h =
      some (.ok v,t)) : ∃ s, v = .str s :=
  edge _ _ _ _ _ input (absent (permuted order)) (fun a ha => ((permuted order).2 a ha).2) ok
#print axioms forward
#print axioms collision
end ForwardKeys
