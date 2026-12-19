import HelperReadback
namespace ReadbackJoin
open HelperReadback

theorem distribute (tail : List Effect) (a b : Bool) :
    tail.foldl next (a && b) = (tail.foldl next a && tail.foldl next b) := by
  induction tail generalizing a b with
  | nil => rfl
  | cons e es ih =>
    simp only [List.foldl_cons]
    have meet : next (a && b) e = (next a e && next b e) := by cases e <;> rfl
    rw [meet,ih]

inductive Plan where
  | effects (es : List Effect)
  | fork (l r : Plan) (tail : List Effect)

def run (init : Bool) : Plan → Bool
  | .effects es => es.foldl next init
  | .fork l r tail => tail.foldl next (run init l && run init r)

inductive Path : Plan → List Effect → Prop
  | straight : Path (.effects es) es
  | left : Path l es → Path (.fork l r tail) (es ++ tail)
  | right : Path r es → Path (.fork l r tail) (es ++ tail)

theorem exactMeet (p : Plan) (init : Bool) (suffix : List Effect) :
    suffix.foldl next (run init p) = true ↔
      ∀ es, Path p es → (es ++ suffix).foldl next init = true := by
  induction p generalizing suffix with
  | effects es =>
    simp only [run]
    constructor
    · intro h _ path; cases path; simpa using h
    · intro h; simpa using h _ .straight
  | fork l r tail a b =>
    rw [run,← List.foldl_append,distribute,Bool.and_eq_true,a,b]
    constructor
    · rintro ⟨hl,hr⟩ _ path
      cases path with
      | left prior => simpa using hl _ prior
      | right prior => simpa using hr _ prior
    · intro h
      exact ⟨fun _ prior => by simpa using h _ (.left prior),
             fun _ prior => by simpa using h _ (.right prior)⟩

theorem readback (p : Plan) (k : Cell) :
    run false p = true ↔ ∀ es, Path p es → ∀ out, Call k true es false out → out = true := by
  simpa only [← sharp,List.append_nil,List.foldl_nil] using exactMeet p false []
theorem normal {V : Type} {arg out ignored : V} (ok : run false p = true)
    (path : Path p es) (r : Call k arg es ignored out) : out = arg := by
  have h := (exactMeet p false []).mp ok es path
  exact generic r (by simpa using h) (fun x => x = arg) rfl

example : run false (.fork (.effects [.unknown]) (.effects [.writeArg]) [.preserve]) = false := rfl
example : run false (.fork (.effects [.unknown]) (.effects [.writeArg]) [.writeArg,.preserve]) = true := rfl
#print axioms normal
#print axioms readback
end ReadbackJoin
