import Memo
open RubyEval ReaderBridge ReaderBridge.Writer Sigfactory.SourceExits
namespace WriterType
def signature (s : Site) := bytes ("class Box\n  def run: (::Coupon) -> " ++
  (if s.fails then "bot" else if s.direct then "::Coupon" else "false") ++ "\nend\n")

theorem sound {src sig t e h v post} {C : Nat → Prop} {s : Site}
    (checkedSite : checkSite src s .arg = some t)
    (readback : sig = signature s)
    (arg : Memo.isCoupon C e.argument)
    (normal : Allows e h t (.normal v) post) :
    src = source s .arg ∧ sig = signature s ∧ s.fails = false ∧
    (if s.direct then Memo.isCoupon C v else v = .boolean false) ∧
    post e.self key = some e.argument := by
  obtain ⟨hs,_,ht⟩ := boundSite checkedSite
  subst t
  refine ⟨hs,readback,?_⟩
  have hr := normal.1
  have rhs : run e h (lower .arg) = (.normal e.argument,h) := rfl
  rw [result s rhs] at hr
  cases hf : s.fails <;> cases hd : s.direct <;>
    simp [hf,hd] at hr ⊢ <;> obtain ⟨rfl,rfl⟩ := hr <;> simp [arg]

theorem raised {src t} (s : Site) (e : Env) (h : Heap)
    (checkedSite : checkSite src s .arg = some t) (fails : s.fails = true) :
    ∃ post, run e h t = (.raised,post) ∧ post e.self key = some e.argument := by
  rw [(boundSite checkedSite).2.2, result s (c := .arg) (v := e.argument) (mid := h) rfl]
  simp [fails]

def row (s : Site) :=
  let a := {s with offset := (bytes (start s)).length}
  let src := source a .arg
  (src,signature a,(checkSite src a .arg).isSome,
    (checkSite src {a with offset := a.offset+1} .arg).isSome,
    (checkSite src {a with direct := !a.direct} .arg).isSome)
#eval (Lean.toJson ([true,false].flatMap fun d => [true,false].map fun f => row ⟨d,f,0⟩)).compress
end WriterType
#print axioms WriterType.sound
#print axioms WriterType.raised
